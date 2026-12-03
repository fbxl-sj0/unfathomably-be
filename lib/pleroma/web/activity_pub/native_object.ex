# Unfathomably BE
# ----------------
#
# File: native_object.ex
#
# Purpose:
#   Build locally authored ActivityPub objects for the bounded workflows
#   exposed by the Worlds frontend.
#
# Responsibilities:
#   - validate per-workflow fields and uploaded media identifiers
#   - map safe inputs to fixed ActivityPub vocabularies
#   - reuse normal post formatting, addressing, attachments, MRF, and delivery
#
# This file intentionally does not accept arbitrary JSON-LD, fetch reference
# URLs, store uploads, or implement object rendering.

defmodule Pleroma.Web.ActivityPub.NativeObject do
  import Ecto.Query, only: [from: 2]

  require Pleroma.Constants

  @moduledoc """
  Creates safe, locally authored objects for the Worlds interface.

  The public API selects a workflow and supplies only fields defined for that
  workflow. Unknown fields are rejected instead of being copied to JSON-LD.
  Uploaded media IDs are resolved by `ActivityDraft`, which preserves the same
  ownership and attachment limits used for ordinary posts.
  """

  alias Pleroma.Activity
  alias Pleroma.AudioLibrary
  alias Pleroma.BookShelfEntry
  alias Pleroma.GroupMembership
  alias Pleroma.Object
  alias Pleroma.Repo
  alias Pleroma.User
  alias Pleroma.Web.ActivityPub.BookCatalogue
  alias Pleroma.Web.ActivityPub.Builder
  alias Pleroma.Web.ActivityPub.CoordinationResponse
  alias Pleroma.Web.ActivityPub.CustomObject
  alias Pleroma.Web.ActivityPub.JSONSafety
  alias Pleroma.Web.ActivityPub.Marketplace
  alias Pleroma.Web.ActivityPub.NativeObjectRevision
  alias Pleroma.Web.ActivityPub.NeoDBActivityDiscovery
  alias Pleroma.Web.ActivityPub.Pipeline
  alias Pleroma.Web.ActivityPub.Utils
  alias Pleroma.Web.ActivityPub.Visibility
  alias Pleroma.Web.CommonAPI.ActivityDraft
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.FederatedTarget

  @namespace "https://unfathomably.social/ns#"
  @family_field @namespace <> "family"
  @kind_field @namespace <> "kind"
  @detail_field @namespace <> "detail"
  @secondary_field @namespace <> "secondary"
  @reference_field @namespace <> "reference"
  @software_project_type @namespace <> "SoftwareProject"
  @coordination_context %{
    # Existing Mutual Aid implementations use the historical ValueFlows IRI
    # while current RDF-native implementations use the ontology IRI. Keep the
    # legacy prefix for the object types already on the wire, but resolve every
    # compact property we emit through the current vocabulary so JSON-LD stores
    # do not silently discard lifecycle and participant data.
    "ValueFlows" => "https://w3id.org/valueflows#",
    "vf" => "https://w3id.org/valueflows/ont/vf#",
    "action" => "vf:action",
    "finished" => "vf:finished",
    "hasEnd" => "vf:hasEnd",
    "hasNumericalValue" => "vf:hasNumericalValue",
    "hasUnit" => "vf:hasUnit",
    "maid" => "https://mutual-aid.app/ns/core#",
    "pair" => "http://virtual-assembly.org/ontologies/pair#",
    "provider" => %{"@id" => "vf:provider", "@type" => "@id"},
    "publishes" => %{"@id" => "vf:publishes", "@type" => "@id"},
    "purpose" => "vf:purpose",
    "receiver" => %{"@id" => "vf:receiver", "@type" => "@id"},
    "reciprocal" => "ValueFlows:reciprocal",
    "resource" => @namespace <> "resource",
    "resourceQuantity" => "vf:resourceQuantity",
    "satisfies" => %{"@id" => "vf:satisfies", "@type" => "@id"},
    "skills" => @namespace <> "skills",
    "state" => @namespace <> "state"
  }
  @coordination_proposal_types [
    "ValueFlows:Proposal",
    "https://w3id.org/valueflows#Proposal",
    "https://w3id.org/valueflows/ont/vf#Proposal",
    "vf:Proposal",
    "maid:Offer",
    "https://mutual-aid.app/ns/core#Offer",
    "maid:Request",
    "https://mutual-aid.app/ns/core#Request"
  ]
  @templates %{
    "audio" => %{type: "Audio", kind: "audio_release"},
    "video" => %{type: "Video", kind: "video"},
    "longform" => %{type: "Article", kind: "longform_article"},
    # Pixelfed and the broader microblogging ecosystem model a social photo
    # post as a Note with image attachments. A top-level Image is a media
    # object, and stock Pixelfed acknowledges but intentionally ignores it.
    # Keep the richer photo identity in the native family and kind fields.
    "photo" => %{type: "Note", kind: "photo_story"},
    "smithereen_album" => %{
      type: "PhotoAlbum",
      kind: "smithereen_photo_album",
      family: "photo",
      defaults: %{"smithereen_kind" => "album"}
    },
    "smithereen_topic" => %{
      type: "Note",
      kind: "smithereen_board_topic",
      family: "groups"
    },
    "books" => %{type: "Review", kind: "book_review"},
    "book_author" => %{
      type: "Author",
      kind: "book_author",
      family: "books",
      defaults: %{"book_action" => "author"}
    },
    "book_work" => %{
      type: "Work",
      kind: "book_work",
      family: "books",
      defaults: %{"book_action" => "work"}
    },
    "book_edition" => %{
      type: "Edition",
      kind: "book_edition",
      family: "books",
      defaults: %{"book_action" => "edition"}
    },
    "bookmarks" => %{type: "Note", kind: "bookmark"},
    "software" => %{type: "Ticket", kind: "software_ticket"},
    "software_project" => %{
      type: @software_project_type,
      kind: "software_project",
      family: "software",
      defaults: %{"project_status" => "active"}
    },
    "models" => %{type: "Note", kind: "three_dimensional_model"},
    "markets" => %{type: "maid:Offer", kind: "market_listing"},
    "games" => %{type: "Game", kind: "game"},
    "routes" => %{type: "Note", kind: "route"},
    "culture" => %{type: "Article", kind: "culture_activity"},
    "coordination" => %{type: "ValueFlows:Proposal", kind: "coordination_proposal"},
    "publishing" => %{type: "Document", kind: "publication"}
  }

  @field_specs %{
    "audio" => %{
      "album" => {:text, 160},
      "artist" => {:text, 160},
      "genres" => {:text, 200},
      "license" => {:text, 120},
      "release_date" => :date,
      "track_number" => {:integer, 1, 9_999}
    },
    "video" => %{
      "category" => {:text, 80},
      "channel" => {:text, 160},
      "language" => {:text, 32},
      "license" => {:text, 120},
      "tags" => {:text, 200}
    },
    "longform" => %{
      "byline" => {:text, 160},
      "language" => {:text, 32},
      "license" => {:text, 120},
      "published_at" => :date,
      "subtitle" => {:text, 200},
      "tags" => {:text, 200}
    },
    "photo" => %{
      "album" => {:text, 160},
      "license" => {:text, 120},
      "location" => {:text, 160},
      "smithereen_kind" => {:enum, ~w[album social]},
      "target_actor" => :url,
      "taken_at" => :datetime
    },
    "groups" => %{
      "target_group" => :url
    },
    "books" => %{
      "author" => {:text, 160},
      "book_action" => {:enum, ~w[review comment quote author work edition]},
      "author_uri" => :url,
      "author_uris" => {:urls, 8},
      "bnf_id" => {:text, 255},
      "format" => {:text, 120},
      "librarything_key" => {:text, 255},
      "pages" => {:integer, 1, 1_000_000},
      "publisher" => {:text, 160},
      "published_at" => :date,
      "subtitle" => {:text, 200},
      "edition" => {:text, 120},
      "isbn" => :isbn,
      "language" => {:text, 32},
      "page" => {:integer, 1, 1_000_000},
      "quote" => {:text, 5_000},
      "rating" => :book_rating,
      "series" => {:text, 160},
      "series_number" => {:text, 80}
    },
    "bookmarks" => %{
      "site_name" => {:text, 160},
      "tags" => {:text, 200},
      "url" => :url
    },
    "software" => %{
      "homepage" => :url,
      "labels" => {:text, 200},
      "license" => {:text, 120},
      "priority" => {:enum, ~w[low normal high urgent]},
      "project_status" => {:enum, ~w[active maintenance archived]},
      "repository" => :url,
      "state" => {:enum, ~w[open in_progress resolved closed]},
      "ticket_kind" => {:enum, ~w[bug feature task security documentation]},
      "topics" => {:text, 200},
      "version" => {:text, 80}
    },
    "models" => %{
      "category" => {:text, 80},
      "collection" => {:text, 160},
      "creator" => {:text, 160},
      "file_format" => {:text, 40},
      "license" => {:text, 120},
      "printable" => :boolean,
      "scale" => {:text, 60},
      "tags" => {:text, 200},
      "version" => {:text, 80}
    },
    "markets" => %{
      "condition" => {:enum, ~w[new like_new good fair parts]},
      "currency" => :currency,
      "delivery" => {:enum, ~w[pickup shipping either digital]},
      "expires" => :date,
      "latitude" => {:decimal_range, 3, 6, -90, 90},
      "listing_mode" => {:enum, ~w[sell giveaway wanted]},
      "listing_type" => {:enum, ~w[offer request]},
      "location" => {:text, 160},
      "longitude" => {:decimal_range, 3, 6, -180, 180},
      "price" => {:decimal, 9, 2},
      "quantity" => {:decimal, 7, 2},
      "share_with_marketplaces" => :boolean,
      "tags" => {:text, 200}
    },
    "games" => %{
      "fen" => {:text, 120},
      "game_kind" => {:enum, ~w[chess tabletop video puzzle match other]},
      "platform" => {:text, 80},
      "players" => {:text, 160},
      "start_time" => :datetime,
      "state" => {:enum, ~w[planned active complete abandoned]}
    },
    "routes" => %{
      "difficulty" => {:enum, ~w[easy moderate hard expert]},
      "distance" => {:decimal, 7, 2},
      "distance_unit" => {:enum, ~w[km mi m]},
      "duration" => {:text, 80},
      "elevation_gain" => {:decimal, 7, 2},
      "elevation_loss" => {:decimal, 7, 2},
      "latitude" => {:decimal_range, 3, 6, -90, 90},
      "location" => {:text, 160},
      "longitude" => {:decimal_range, 3, 6, -180, 180},
      "route_kind" => {:enum, ~w[trail hike run ride walk paddle other]},
      "start_time" => :datetime,
      "tags" => {:text, 200}
    },
    "culture" => %{
      "category" => {:enum, ~w[film series album podcast performance exhibition game other]},
      "rating" => {:integer, 1, 10},
      "status" => {:enum, ~w[wishlist progress complete dropped]}
    },
    "coordination" => %{
      "due" => :datetime,
      "flow_action" => {:enum, ~w[transfer work use produce deliver-service consume]},
      "location" => {:text, 160},
      "purpose" => {:enum, ~w[offer request]},
      "quantity" => {:decimal, 9, 2},
      "response_kind" => {:enum, ~w[proposal commitment]},
      "resource" => {:text, 200},
      "skills" => {:text, 200},
      "unit" => {:text, 40}
    },
    "publishing" => %{
      "author" => {:text, 160},
      "format" => {:text, 80},
      "language" => {:text, 32},
      "level" => {:text, 80},
      "license" => {:text, 120},
      "published_at" => :date,
      "subject" => {:text, 160}
    }
  }

  @default_fields %{
    "books" => %{"book_action" => "review"},
    "software" => %{"priority" => "normal", "state" => "open", "ticket_kind" => "bug"},
    "markets" => %{"listing_type" => "offer", "share_with_marketplaces" => false},
    "games" => %{"game_kind" => "other", "state" => "planned"},
    "routes" => %{"distance_unit" => "km", "route_kind" => "trail"},
    "culture" => %{"category" => "other"},
    "coordination" => %{"flow_action" => "transfer", "purpose" => "offer"}
  }

  @maximum_title_length 200
  @maximum_spoiler_text_length 500
  @maximum_reference_length 2_048
  @maximum_media_count 4
  @maximum_field_count 16
  # Workflow numbers have at most nine integral digits. This generous text
  # budget preserves normal scalar representations without parsing huge integers.
  @maximum_numeric_field_bytes 64
  @visibility_values ~w[public unlisted private]
  @forgefed_ticket_actor_types ~w[Project Repository TicketTracker]
  @editable_update_families ~w[audio longform photo routes video]
  @editable_update_kinds ~w[smithereen_board_topic book_author book_work book_edition]
  @wanderer_metric_tag_names ~w[category difficulty distance duration elevation_gain elevation_loss]
  @preserved_update_fields ~w[
    id published actor attributedTo to cc bto bcc audience context inReplyTo library libraryName
    channel target
  ]
  @preserved_update_media_fields ~w[
    attachment bitrate duration cover image icon mediaType size url uuid views
  ]

  @spec create(User.t(), map()) :: {:ok, Pleroma.Activity.t()} | {:error, term()}
  def create(%User{} = user, params) when is_map(params) do
    with {:ok, family, template} <- validate_template(param(params, :template)),
         {:ok, audio_library} <-
           validate_audio_library(user, family, param(params, :library_id)),
         {:ok, video_channel} <-
           validate_video_channel(user, family, param(params, :channel_group_id)),
         {:ok, title} <-
           validate_required_text(param(params, :title), "Title", @maximum_title_length),
         {:ok, content} <- validate_required_text(param(params, :content), "Description", nil),
         {:ok, spoiler_text} <-
           validate_optional_text(
             param(params, :spoiler_text),
             "Content warning",
             @maximum_spoiler_text_length
           ),
         {:ok, reference} <- validate_reference(param(params, :reference_url)),
         {:ok, media_ids} <- validate_media_ids(param(params, :media_ids)),
         {:ok, fields} <- prepare_fields(family, param(params, :fields), params, template),
         :ok <- BookCatalogue.validate_template(template, fields),
         :ok <- BookCatalogue.validate_creator(user, family, fields),
         fields <- put_video_channel_name(fields, video_channel),
         :ok <- validate_workflow(family, fields, reference, media_ids),
         {:ok, coordination_source} <-
           validate_coordination_source(user, family, fields, reference),
         {:ok, visibility} <- validate_coordination_visibility(fields, param(params, :visibility)),
         visibility <- coordination_visibility(fields, visibility),
         :ok <- BookCatalogue.validate_visibility(family, fields, visibility),
         draft_params <-
           %{
             content_type: "text/plain",
             media_ids: media_ids,
             sensitive: is_binary(spoiler_text),
             spoiler_text: spoiler_text || "",
             status: content,
             language: param(params, :language),
             visibility: visibility
           }
           |> maybe_put(:group_id, video_channel && video_channel.id),
         {:ok, draft} <-
           ActivityDraft.create(user, draft_params),
         :ok <- validate_model_resource(family, reference, draft.object),
         :ok <- BookCatalogue.validate_uploaded_media(family, fields, media_ids, draft.object),
         :ok <- BookCatalogue.validate_cover(family, fields, draft.object),
         object <-
           draft.object
           |> put_plain_text_source(content)
           |> build_object(
             user,
             family,
             template,
             title,
             reference,
             fields,
             visibility
           )
           |> put_audio_library(audio_library)
           |> put_coordination_commitment(coordination_source)
           |> put_smithereen_delivery(family, fields),
         recipients <-
           Enum.uniq(
             draft.to ++
               draft.cc ++
               AudioLibrary.audience(audio_library) ++
               coordination_recipients(coordination_source) ++
               smithereen_recipients(family, fields)
           ),
         {:ok, create_data, _meta} <- Builder.create(user, object, recipients),
         create_data <- put_audio_library_delivery(create_data, audio_library),
         {:ok, create_data} <- Marketplace.add_peer_recipients(create_data, object),
         {:ok, activity} <-
           publish_native_creation(user, family, create_data, object, fields, reference) do
      {:ok, activity}
    else
      nil -> {:error, :native_object_not_found}
      error -> error
    end
  end

  def create(_user, _params), do: {:error, "Invalid native object request"}

  # A native Create can require a companion actor or a second protocol request.
  # Returning an error tuple from Repo.transaction/2 would commit its earlier
  # writes. Own the whole publication and explicitly roll back any failed step.
  # Nested pipelines reserve jobs here, but hold live effects for this commit.
  defp publish_native_creation(user, family, create_data, object, fields, reference) do
    Repo.transaction(
      fn ->
        with {:ok, activity, _meta} <-
               Pipeline.common_pipeline(create_data, local: true, native_creation_owner: user),
             :ok <- maybe_publish_smithereen_topic_request(user, family, object, fields),
             :ok <- maybe_publish_forgefed_ticket_offer(user, family, object, fields, reference),
             %Activity{} = activity <- Activity.get_by_id_with_object(activity.id) do
          activity
        else
          error -> Repo.rollback(native_creation_error(error))
        end
      end,
      Pleroma.Utils.query_timeout()
    )
  end

  # Preserve explicit client refusal text without exposing nested transaction
  # wrappers as successful results or losing phase-tagged diagnostic failures.
  defp native_creation_error({:error, reason}), do: native_creation_error(reason)
  defp native_creation_error({:reject, reason}), do: reason
  defp native_creation_error(nil), do: :native_object_not_found
  defp native_creation_error(reason), do: reason

  # Smithereen boards are controlled by their Group actor. A person asks the
  # group to create a topic with TopicCreationRequest; the group then returns
  # Accept.result and publishes the authoritative BoardTopic. Keeping the
  # locally authored entry as a Note avoids falsely claiming that the person
  # controls the remote group's BoardTopic identity.
  defp maybe_publish_smithereen_topic_request(
         %User{} = user,
         "groups",
         %{"https://unfathomably.social/ns#kind" => "smithereen_board_topic"} = object,
         %{"target_group" => target}
       ) do
    case smithereen_group_target(target) do
      %User{} ->
        request = %{
          "@context" => [
            "https://www.w3.org/ns/activitystreams",
            %{
              "sm" => "http://smithereen.software/ns#",
              "TopicCreationRequest" => "sm:TopicCreationRequest"
            }
          ],
          "id" => smithereen_request_id(user.ap_id, object["id"]),
          "type" => "TopicCreationRequest",
          "actor" => user.ap_id,
          "to" => [target],
          "cc" => [],
          "name" => object["name"],
          "published" => object["published"],
          "object" => %{
            "id" => object["id"],
            "type" => "Note",
            "attributedTo" => user.ap_id,
            "content" => object["content"],
            "mediaType" => object["mediaType"] || "text/html",
            "published" => object["published"],
            "to" => [target],
            "url" => object["url"] || object["id"]
          }
        }

        case Pipeline.common_pipeline(request, local: true) do
          {:ok, %Activity{}, _meta} -> :ok
          {:error, _reason} = error -> error
          {:reject, reason} -> {:error, reason}
        end

      nil ->
        {:error, "Choose a cached remote group that can receive board topics"}
    end
  end

  defp maybe_publish_smithereen_topic_request(_user, _family, _object, _fields), do: :ok

  defp smithereen_group_target(target) when is_binary(target) do
    case User.get_cached_by_ap_id(target) do
      %User{local: false, actor_type: "Group"} = group -> group
      _other -> nil
    end
  end

  defp smithereen_group_target(_target), do: nil

  defp smithereen_recipients(
         "photo",
         %{"smithereen_kind" => "album", "target_actor" => target}
       ) do
    case User.get_cached_by_ap_id(target) do
      %User{local: false} -> [target]
      _other -> []
    end
  end

  defp smithereen_recipients(_family, _fields), do: []

  defp put_smithereen_delivery(object, family, fields) do
    recipients = smithereen_recipients(family, fields)

    Map.update(object, "to", recipients, fn existing ->
      Enum.uniq(List.wrap(existing) ++ recipients)
    end)
  end

  defp smithereen_request_id(actor_id, object_id) do
    digest =
      :crypto.hash(:sha256, actor_id <> <<0>> <> object_id <> <<0>> <> "TopicCreationRequest")
      |> Base.url_encode64(padding: false)

    Endpoint.url() <> "/activities/" <> digest
  end

  # ForgeFed issue trackers accept a Ticket as the embedded object of an Offer,
  # then return the authoritative issue URI in Accept.result. The ordinary
  # Create above remains the local, streamable status; this second activity is
  # the protocol transaction that asks a known remote tracker to create its
  # native issue. Arbitrary repository links are deliberately not contacted.
  defp maybe_publish_forgefed_ticket_offer(
         %User{} = user,
         "software",
         object,
         fields,
         reference
       ) do
    target = fields["repository"] || reference

    case forgefed_ticket_target(target) do
      %User{} = tracker ->
        target = tracker.ap_id

        ticket =
          %{
            "type" => "Ticket",
            "attributedTo" => user.ap_id,
            "summary" => object["name"],
            "content" => object["content"],
            "mediaType" => object["mediaType"] || "text/html",
            "context" => target
          }
          |> maybe_put("source", forgefed_ticket_source(object["source"]))

        offer = %{
          "@context" => [
            "https://www.w3.org/ns/activitystreams",
            "https://forgefed.org/ns"
          ],
          "id" => forgefed_offer_id(user.ap_id, object["id"]),
          "type" => "Offer",
          "actor" => user.ap_id,
          "to" => [target],
          "cc" => [],
          "context" => object["id"],
          "target" => target,
          "published" => object["published"] || Utils.make_date(),
          "object" => ticket
        }

        case Pipeline.common_pipeline(offer, local: true) do
          {:ok, %Activity{}, _meta} -> :ok
          {:error, _reason} = error -> error
          {:reject, reason} -> {:error, reason}
        end

      nil ->
        :ok
    end
  end

  defp maybe_publish_forgefed_ticket_offer(_user, _family, _object, _fields, _reference),
    do: :ok

  # Vervis parses ForgeFed Ticket source as Pandoc Markdown. Keep the ordinary
  # local object's editable source unchanged, but advertise the embedded Ticket
  # using the interoperable media type expected by a native issue tracker.
  defp forgefed_ticket_source(%{"content" => content})
       when is_binary(content) and content != "" do
    %{
      "content" => content,
      "mediaType" => "text/markdown; variant=Pandoc"
    }
  end

  defp forgefed_ticket_source(_source), do: nil

  defp forgefed_ticket_target(target) when is_binary(target) do
    case User.get_cached_by_ap_id(target) do
      %User{local: false, actor_type: actor_type} = user
      when actor_type in @forgefed_ticket_actor_types ->
        user

      _ ->
        nil
    end
  end

  defp forgefed_ticket_target(_target), do: nil

  defp forgefed_offer_id(actor_id, ticket_id)
       when is_binary(actor_id) and is_binary(ticket_id) do
    digest =
      :crypto.hash(:sha256, actor_id <> <<0>> <> ticket_id <> <<0>> <> "ForgeFedOffer")
      |> Base.url_encode64(padding: false)

    Endpoint.url() <> "/activities/" <> digest
  end

  @doc "Updates an author-owned editable Worlds object through its bounded vocabulary."
  @spec update(User.t(), String.t(), map()) ::
          {:ok, Activity.t()} | {:error, term()}
  def update(%User{} = user, activity_id, params)
      when is_binary(activity_id) and is_map(params) do
    with %Activity{} = activity <- Activity.get_by_id_with_object(activity_id),
         %Object{} = original <- Object.normalize(activity, fetch: false),
         {:ok, family, template} <- validate_template(param(params, :template)),
         true <- editable_update?(family, template) or {:error, :unsupported_template},
         :ok <- validate_native_update_target(user, activity, original, family, template),
         {:ok, title} <-
           validate_required_text(param(params, :title), "Title", @maximum_title_length),
         {:ok, content} <- validate_required_text(param(params, :content), "Description", nil),
         {:ok, spoiler_text} <-
           validate_optional_text(
             param(params, :spoiler_text),
             "Content warning",
             @maximum_spoiler_text_length
           ),
         {:ok, reference} <- validate_reference(param(params, :reference_url)),
         {:ok, media_ids} <- validate_media_ids(param(params, :media_ids)),
         {:ok, fields} <- prepare_fields(family, param(params, :fields), params, template),
         :ok <- BookCatalogue.validate_template(template, fields),
         :ok <- BookCatalogue.validate_creator(user, family, fields),
         :ok <-
           validate_workflow(
             family,
             fields,
             reference,
             update_media_for_validation(media_ids, original)
           ),
         {:ok, visibility} <- validate_visibility(param(params, :visibility)),
         :ok <- BookCatalogue.validate_visibility(family, fields, visibility),
         :ok <- validate_unchanged_visibility(original, visibility),
         :ok <- BookCatalogue.validate_author_update(original.data, fields),
         draft_params <- %{
           content_type: "text/plain",
           media_ids: media_ids,
           sensitive: is_binary(spoiler_text),
           spoiler_text: spoiler_text || "",
           status: content,
           language: param(params, :language) || original.data["language"],
           visibility: visibility
         },
         {:ok, draft} <- ActivityDraft.create(user, draft_params),
         :ok <- BookCatalogue.validate_uploaded_media(family, fields, media_ids, draft.object),
         :ok <- BookCatalogue.validate_cover(family, fields, draft.object),
         object <-
           draft.object
           |> put_plain_text_source(content)
           |> build_object(user, family, template, title, reference, fields, visibility)
           |> preserve_update_identity(original.data)
           |> refresh_update_template_fields(family, title, reference, fields)
           |> Map.put("updated", NativeObjectRevision.next_timestamp(original.data)),
         {:ok, update} <-
           publish_native_edit(user, activity, original, family, template, object, params),
         :ok <- maybe_publish_smithereen_topic_rename(user, original.data, object, title),
         :ok <- Pleroma.Web.ActivityPub.Utils.maybe_handle_group_updates(update),
         %Activity{} = updated_activity <- Activity.get_by_id_with_object(activity.id) do
      {:ok, updated_activity}
    else
      nil -> {:error, :not_found}
      {:error, _reason} = error -> error
      _ -> {:error, "The native object could not be updated"}
    end
  end

  def update(_user, _activity_id, _params), do: {:error, "Invalid native object request"}

  # Draft validation may take time. Recheck authority and the editor snapshot
  # against the locked row immediately before the existing Update pipeline.
  # Legacy clients without a revision still cannot win an in-flight stale race.
  defp publish_native_edit(user, activity, original, family, template, object, params) do
    expected =
      case param(params, :expected_updated_at) do
        nil -> NativeObjectRevision.current(original.data)
        supplied -> supplied
      end

    case Repo.transaction(fn ->
           with %Object{} = locked <-
                  Repo.one(from(row in Object, where: row.id == ^original.id, lock: "FOR UPDATE")),
                :ok <- validate_native_update_target(user, activity, locked, family, template),
                :ok <- NativeObjectRevision.validate(locked.data, expected),
                true <- not is_nil(expected) or locked.data == original.data,
                {:ok, update_data, _meta} <- Builder.update(user, object),
                update_data <- put_native_update_delivery(update_data, family, locked.data),
                {:ok, update, _meta} <- Pipeline.common_pipeline(update_data, local: true) do
             update
           else
             nil -> Repo.rollback(:not_found)
             false -> Repo.rollback({:stale_native_edit, nil})
             {:error, reason} -> Repo.rollback(reason)
             other -> Repo.rollback({:native_edit_failed, other})
           end
         end) do
      {:ok, %Activity{} = update} -> {:ok, update}
      {:error, reason} -> {:error, reason}
    end
  end

  # The remote Group owns its BoardTopic, so editing the local opening Note is
  # not enough to rename the topic. Smithereen exposes a dedicated request for
  # the author to ask that Group to perform the authoritative rename.
  defp maybe_publish_smithereen_topic_rename(
         %User{} = user,
         %{@kind_field => "smithereen_board_topic", "name" => old_name, "target" => target},
         %{"name" => new_name},
         title
       )
       when old_name != new_name do
    with %{"id" => topic_id, "type" => type, "attributedTo" => group_id} <- target,
         "BoardTopic" <- CustomObject.short_type(type),
         %User{} <- smithereen_group_target(group_id),
         %Object{data: topic_object} <- Object.get_by_ap_id(topic_id),
         "BoardTopic" <- CustomObject.short_type(topic_object["type"]),
         ^group_id <- topic_object["attributedTo"] do
      request = %{
        "@context" => [
          "https://www.w3.org/ns/activitystreams",
          %{
            "sm" => "http://smithereen.software/ns#",
            "TopicRenameRequest" => "sm:TopicRenameRequest"
          }
        ],
        "actor" => user.ap_id,
        "cc" => [],
        "id" => Utils.generate_activity_id(),
        "name" => title,
        "object" => Map.drop(topic_object, ["_unfathomably_native"]),
        "published" => Utils.make_date(),
        "to" => [group_id],
        "type" => "TopicRenameRequest"
      }

      case Pipeline.common_pipeline(request, local: true) do
        {:ok, %Activity{}, _meta} -> :ok
        {:error, _reason} = error -> error
      end
    else
      _not_an_authoritative_remote_topic -> :ok
    end
  end

  defp maybe_publish_smithereen_topic_rename(_user, _original, _updated, _title), do: :ok

  defp validate_native_update_target(
         %User{id: user_id},
         %Activity{data: %{"type" => "Create"}} = activity,
         %Object{data: %{@family_field => object_family} = object_data},
         family,
         template
       )
       when not is_nil(user_id) do
    if object_family == family and editable_update?(family, template) and
         BookCatalogue.update_identity?(activity, object_data, template) do
      # A Create envelope alone cannot confer ownership of its stored object.
      # Resolve both through existing identity records, without fetching; a
      # confirmed actor alias may still refer to the same stable owner ID.
      case {Activity.user_actor(activity), native_update_object_author(object_data)} do
        {%User{id: ^user_id}, %User{id: ^user_id}} -> :ok
        _ -> {:error, :forbidden}
      end
    else
      {:error, "Only an authored editable native object can be edited here"}
    end
  end

  defp validate_native_update_target(_user, _activity, _object, _family, _template),
    do: {:error, "Only an authored editable native object can be edited here"}

  defp native_update_object_author(%{"actor" => actor})
       when is_binary(actor) and actor != "" do
    if JSONSafety.text?(actor), do: User.get_cached_by_ap_id(actor)
  end

  defp native_update_object_author(_object_data), do: nil

  defp editable_update?(family, template) do
    family in @editable_update_families or template[:kind] in @editable_update_kinds
  end

  defp validate_unchanged_visibility(original, visibility) do
    if Visibility.get_visibility(original) == visibility do
      :ok
    else
      {:error, "A native object's audience cannot be changed while editing"}
    end
  end

  defp preserve_update_identity(object, original) do
    object
    |> preserve_fields(original, @preserved_update_fields)
    |> preserve_update_media(original)
  end

  defp preserve_update_media(%{"attachment" => attachment} = object, _original)
       when attachment not in [nil, []],
       do: object

  defp preserve_update_media(object, original) do
    # The native editor currently sends metadata-only edits without selecting
    # the already-uploaded file again. ActivityDraft represents that omission
    # as an empty attachment list, which must not turn a playable Audio or Video
    # object into a metadata-only shell. A non-empty replacement remains usable.
    preserve_fields(object, original, @preserved_update_media_fields)
  end

  # Metadata-only edits retain the attachment already stored on the object.
  # Workflow validation therefore needs to see that media even though no new
  # upload IDs were submitted and preserve_update_media/2 restores it later.
  defp update_media_for_validation([], %{data: data}) when is_map(data) do
    data
    |> Map.get("attachment")
    |> List.wrap()
  end

  defp update_media_for_validation(media_ids, _original), do: media_ids

  defp refresh_update_template_fields(object, "audio", title, reference, fields) do
    put_template_fields(object, "audio", title, reference, fields)
  end

  defp refresh_update_template_fields(object, "routes", title, reference, fields) do
    put_template_fields(object, "routes", title, reference, fields)
  end

  defp refresh_update_template_fields(object, _family, _title, _reference, _fields), do: object

  defp preserve_fields(object, original, fields) do
    Enum.reduce(fields, object, fn field, result ->
      case Map.fetch(original, field) do
        {:ok, value} -> Map.put(result, field, value)
        :error -> Map.delete(result, field)
      end
    end)
  end

  # The standard Mastodon source endpoint reads ActivityStreams `source`.
  # Keep the exact submitted text here instead of asking an editor to reverse
  # rendered HTML, which is lossy for paragraphs, links, and long-form work.
  defp put_plain_text_source(object, content) do
    Map.put(object, "source", %{"content" => content, "mediaType" => "text/plain"})
  end

  defp build_object(object, user, family, template, title, reference, fields, visibility) do
    object
    |> Map.put("id", native_object_id(family))
    |> Map.put("published", Utils.make_date())
    |> Map.put("type", object_type(template, family, fields))
    |> Map.put("actor", user.ap_id)
    |> Map.put("attributedTo", user.ap_id)
    # ActivityStreams names are plain text; escape only when rendering HTML.
    |> Map.put("name", title)
    |> Map.put(@family_field, family)
    |> Map.put(@kind_field, object_kind(template, family, fields))
    |> maybe_put(@detail_field, primary_detail(family, fields))
    |> maybe_put(@secondary_field, secondary_detail(family, fields))
    |> maybe_put(@reference_field, reference)
    |> put_namespaced_fields(fields)
    |> put_template_fields(family, title, reference, fields)
    |> put_discovery_hints(family, visibility)
  end

  # Wanderer v0.20 identifies Trail activities by this canonical path before
  # parsing the embedded Note. Giving native routes a stable, dereferenceable
  # Trail identity also keeps later likes, replies, updates, and deletes tied to
  # the same remote record instead of requiring recipient-specific rewrites.
  defp native_object_id("routes") do
    Endpoint.url() <> "/api/v1/trail/" <> Ecto.UUID.generate()
  end

  defp native_object_id(_family), do: Utils.generate_object_id()

  # Manyfold uses Mastodon's object-level indexable and discoverable terms to
  # decide whether a federated model belongs in its public catalogue. Keep the
  # hint tied to the author's explicit post visibility rather than inferring it
  # later from recipients, where public and unlisted both include as:Public.
  defp put_discovery_hints(object, "models", "public") do
    object
    |> Map.put("indexable", true)
    |> Map.put("discoverable", true)
  end

  defp put_discovery_hints(object, "models", _visibility) do
    object
    |> Map.put("indexable", false)
    |> Map.put("discoverable", false)
  end

  defp put_discovery_hints(object, _family, _visibility), do: object

  defp object_type(_template, "books", %{"book_action" => "author"}), do: "Author"
  defp object_type(_template, "books", %{"book_action" => "work"}), do: "Work"
  defp object_type(_template, "books", %{"book_action" => "edition"}), do: "Edition"

  defp object_type(_template, "books", %{"book_action" => "comment"}), do: "Comment"
  defp object_type(_template, "books", %{"book_action" => "quote"}), do: "Quotation"
  defp object_type(_template, "markets", %{"listing_type" => "request"}), do: "maid:Request"

  # Bonfire currently has native Intent federation but no incoming Commitment
  # adapter. It searches multi-valued ActivityPub types in order, so keeping
  # Commitment first preserves the authoritative ValueFlows meaning while the
  # Intent type lets Bonfire retain useful native coordination state. Note stays
  # last for general ActivityPub implementations that understand neither type.
  defp object_type(_template, "coordination", %{"response_kind" => "commitment"}),
    do: ["ValueFlows:Commitment", "ValueFlows:Intent", "Note"]

  defp object_type(_template, "coordination", %{"purpose" => "request"}),
    do: ["ValueFlows:Proposal", "maid:Request"]

  defp object_type(_template, "coordination", _fields),
    do: ["ValueFlows:Proposal", "maid:Offer"]

  defp object_type(template, _family, _fields), do: template.type

  defp object_kind(_template, "books", %{"book_action" => "comment"}), do: "book_comment"
  defp object_kind(_template, "books", %{"book_action" => "quote"}), do: "book_quote"

  defp object_kind(_template, "coordination", %{"response_kind" => "commitment"}),
    do: "coordination_commitment"

  defp object_kind(template, _family, _fields), do: template.kind

  defp put_template_fields(object, "audio", _title, reference, fields) do
    audio_url = first_attachment_url(object) || reference
    artist_name = fields["artist"]
    album_name = fields["album"] || object["name"]
    published = object["published"]
    actor = object["actor"]
    object_id = object["id"]

    artist = %{
      "type" => "Artist",
      "id" => object_id <> "/music/artist",
      "name" => artist_name,
      "published" => published,
      "attributedTo" => actor,
      "tag" => []
    }

    artist_credit = %{
      "type" => "ArtistCredit",
      "id" => object_id <> "/music/artist-credit",
      "artist" => artist,
      "joinphrase" => "",
      "credit" => artist_name,
      "index" => 0,
      "published" => published
    }

    album =
      %{
        "type" => "Album",
        "id" => object_id <> "/music/album",
        "name" => album_name,
        "published" => published,
        "attributedTo" => actor,
        "artist_credit" => [artist_credit],
        "tag" => []
      }
      |> maybe_put("released", fields["release_date"])

    track =
      %{
        "type" => "Track",
        "id" => object_id <> "/music/track",
        "name" => object["name"],
        "published" => published,
        "attributedTo" => actor,
        "artist_credit" => [artist_credit],
        "album" => album,
        "position" => fields["track_number"] || 1,
        "tag" => []
      }
      |> maybe_put("license", fields["license"])

    object
    |> Map.put("updated", object["published"])
    |> Map.put("track", track)
    |> maybe_put("url", audio_links(audio_url, object))
    |> maybe_put("bitrate", first_attachment_value(object, "bitrate"))
    |> maybe_put("duration", first_attachment_value(object, "duration"))
    |> maybe_put("size", first_attachment_value(object, "size"))
    |> maybe_put("artist", fields["artist"])
    |> maybe_put("album", fields["album"])
    |> maybe_put("trackNumber", fields["track_number"])
    |> maybe_put("releaseDate", fields["release_date"])
    |> maybe_put("genres", fields["genres"])
    |> maybe_put("license", fields["license"])
  end

  defp put_template_fields(object, "video", _title, reference, fields) do
    video_url = first_attachment_url(object) || reference

    object
    |> Map.put("uuid", native_video_uuid(object["id"]))
    |> Map.put("views", 0)
    |> Map.put("duration", native_video_duration(object))
    |> Map.put("mediaType", "text/html")
    |> Map.put("icon", native_video_icon())
    |> maybe_put("url", native_video_links(video_url, object))
    |> maybe_put("channel", fields["channel"])
    |> maybe_put("language", remote_identifier(fields["language"]))
    |> maybe_put("tag", topic_tags(fields["tags"]))
    |> maybe_put("licence", remote_identifier(fields["license"]))
    |> maybe_put("license", fields["license"])
  end

  defp put_template_fields(object, "longform", _title, reference, fields) do
    object
    |> maybe_put("url", reference)
    |> maybe_put("subtitle", fields["subtitle"])
    |> maybe_put("author", fields["byline"] || object["actor"])
    |> maybe_put("language", fields["language"])
    |> maybe_put("tags", fields["tags"])
    |> maybe_put("license", fields["license"])
    |> maybe_put("publishedAt", fields["published_at"])
  end

  defp put_template_fields(
         object,
         "photo",
         _title,
         reference,
         %{"smithereen_kind" => "album"} = fields
       ) do
    public_privacy = %{"allowedTo" => [Pleroma.Constants.as_public()]}

    object
    |> Map.put("updated", object["published"])
    |> Map.put("totalItems", 0)
    # Smithereen uses summary for the album description, not a content warning.
    # Preserve the author's independent warning before applying that vocabulary.
    |> Map.put("https://unfathomably.social/ns#contentWarning", object["summary"] || "")
    |> Map.put("summary", object["content"])
    |> Map.put("viewPrivacy", public_privacy)
    |> Map.put("commentPrivacy", public_privacy)
    |> Map.put("displayOrder", 0)
    |> maybe_put("url", reference)
    |> maybe_put("license", fields["license"])
  end

  defp put_template_fields(object, "photo", _title, reference, fields) do
    object
    # A social photo remains a Note whose identity is its ActivityPub object.
    # Putting the image URL here makes Pixelfed treat the file as the status
    # URI and later address replies and Likes to media instead of the Note.
    |> maybe_put("url", reference)
    |> maybe_put("album", fields["album"])
    |> maybe_put("takenAt", fields["taken_at"])
    |> maybe_put("license", fields["license"])
    |> maybe_put_location(fields["location"])
  end

  defp put_template_fields(object, "groups", _title, _reference, fields) do
    target = fields["target_group"]

    # A community owns many discussions. Its actor URI is the delivery target,
    # not a thread context: reusing it here merges unrelated board topics.
    maybe_put(object, "target", target)
  end

  defp put_template_fields(object, "bookmarks", _title, _reference, fields) do
    object
    |> maybe_put("url", fields["url"])
    |> maybe_put("target", fields["url"])
    |> maybe_put("siteName", fields["site_name"])
    |> maybe_put("tags", fields["tags"])
  end

  defp put_template_fields(object, "books", title, reference, %{"book_action" => action} = fields)
       when action in ~w[author work edition] do
    BookCatalogue.put_fields(object, title, reference, fields)
  end

  defp put_template_fields(object, "books", _title, reference, fields) do
    object
    |> maybe_put("inReplyToBook", reference)
    |> maybe_put("inReplyTo", if(fields["book_action"] == "comment", do: reference))
    |> maybe_put("context", if(fields["book_action"] == "comment", do: reference))
    |> maybe_put("author", fields["author"])
    |> maybe_put("edition", fields["edition"])
    |> maybe_put("isbn", fields["isbn"])
    |> maybe_put("inLanguage", fields["language"])
    |> maybe_put("page", fields["page"])
    |> maybe_put("quote", fields["quote"])
    |> maybe_put("rating", fields["rating"])
    |> maybe_put("ratingBest", if(fields["rating"], do: 5))
    |> maybe_put("series", fields["series"])
    |> maybe_put("seriesNumber", fields["series_number"])
  end

  defp put_template_fields(
         %{"type" => @software_project_type} = object,
         "software",
         _title,
         reference,
         fields
       ) do
    project_url = fields["homepage"] || reference || fields["repository"]

    object
    |> maybe_put("url", project_url)
    |> maybe_put("repository", fields["repository"])
    |> maybe_put("homepage", fields["homepage"])
    |> maybe_put("license", fields["license"])
    |> maybe_put("projectStatus", fields["project_status"])
    |> maybe_put("tag", topic_tags(fields["topics"]))
  end

  defp put_template_fields(object, "software", _title, reference, fields) do
    repository = fields["repository"] || reference

    object
    |> maybe_put("context", repository)
    |> maybe_put("target", repository)
    |> maybe_put("repository", repository)
    |> maybe_put("state", fields["state"])
    |> maybe_put("ticketKind", fields["ticket_kind"])
    |> maybe_put("priority", fields["priority"])
    |> maybe_put("version", fields["version"])
    |> maybe_put("labels", fields["labels"])
  end

  defp put_template_fields(object, "models", _title, reference, fields) do
    resource_url = model_attachment_url(object) || reference
    file_format = fields["file_format"] || model_file_format(resource_url)

    object
    |> Map.put("f3di:compatibilityNote", true)
    |> Map.put("f3di:concreteType", "3DModel")
    |> maybe_put("latestVersion", reference)
    |> maybe_put("resourceUrl", resource_url)
    |> maybe_put("version", fields["version"])
    |> maybe_put("license", fields["license"])
    |> maybe_put("spdx:license", spdx_license(fields["license"]))
    |> maybe_put("fileFormat", file_format)
    |> maybe_put("scale", fields["scale"])
    |> maybe_put("category", fields["category"])
    |> maybe_put("printable", fields["printable"])
    |> maybe_put("creator", fields["creator"])
    |> maybe_put("collection", fields["collection"])
    |> maybe_put("tag", topic_tags(fields["tags"]))
  end

  defp put_template_fields(object, "markets", title, reference, fields) do
    object
    |> Map.put("pair:label", title)
    |> Map.put("listingName", title)
    |> maybe_put("maid:offerOfResourceType", reference)
    |> maybe_put("price", fields["price"])
    |> maybe_put("priceCurrency", fields["currency"])
    |> maybe_put("condition", fields["condition"])
    |> maybe_put("listingMode", fields["listing_mode"])
    |> maybe_put("listingType", fields["listing_type"])
    |> maybe_put_location(fields["location"])
    |> maybe_put("latitude", fields["latitude"])
    |> maybe_put("longitude", fields["longitude"])
    |> maybe_put("delivery", fields["delivery"])
    |> maybe_put("quantity", fields["quantity"])
    |> maybe_put("expires", fields["expires"])
    |> maybe_put("marketplaceDelivery", fields["share_with_marketplaces"])
    |> maybe_put("tag", topic_tags(fields["tags"]))
  end

  defp put_template_fields(object, "games", _title, reference, fields) do
    object
    |> maybe_put("target", reference)
    |> maybe_put("resourceUrl", first_attachment_url(object) || reference)
    |> maybe_put("state", fields["state"])
    |> maybe_put("gameKind", fields["game_kind"])
    |> maybe_put("players", fields["players"])
    |> maybe_put("startTime", fields["start_time"])
    |> maybe_put("fen", fields["fen"])
    |> maybe_put("platform", fields["platform"])
  end

  defp put_template_fields(object, "routes", _title, reference, fields) do
    distance = join_measure(fields["distance"], fields["distance_unit"])
    resource_url = route_attachment_url(object) || reference

    object
    |> maybe_put("target", reference)
    |> maybe_put("url", reference || resource_url)
    |> maybe_put("gpxUrl", resource_url)
    |> maybe_put("distance", distance)
    |> maybe_put("difficulty", fields["difficulty"])
    |> maybe_put("duration", fields["duration"])
    |> maybe_put("elevationGain", fields["elevation_gain"])
    |> maybe_put("elevationLoss", fields["elevation_loss"])
    |> maybe_put("routeKind", fields["route_kind"])
    |> maybe_put("startTime", fields["start_time"])
    |> maybe_put_route_location(fields["location"], fields["latitude"], fields["longitude"])
    |> maybe_put("tag", topic_tags(fields["tags"]))
    |> put_wanderer_tags(fields)
    |> put_wanderer_gpx_attachment(resource_url)
  end

  defp put_template_fields(object, "culture", title, reference, fields) do
    catalog = %{
      "href" => reference,
      "name" => title,
      "type" => neodb_catalog_type(fields["category"])
    }

    object
    |> maybe_put("target", reference)
    |> Map.put("relatedWith", neodb_relationships(object, title, reference, fields))
    |> Map.update("tag", [catalog], &(List.wrap(&1) ++ [catalog]))
  end

  defp put_template_fields(
         object,
         "coordination",
         title,
         reference,
         %{"response_kind" => "commitment"}
       ) do
    object
    |> put_coordination_context()
    |> maybe_put("target", reference)
    |> Map.put("pair:label", title)
  end

  defp put_template_fields(object, "coordination", title, reference, fields) do
    purpose = fields["purpose"] || "offer"
    local_actor = object["actor"] || object["attributedTo"]

    intent =
      %{
        "action" => fields["flow_action"] || "transfer",
        "name" => fields["resource"] || title,
        "type" => "ValueFlows:Intent"
      }
      |> maybe_put("resource", fields["resource"])
      |> maybe_put("hasEnd", fields["due"])
      |> maybe_put("skills", fields["skills"])
      |> maybe_put_location(fields["location"])
      |> maybe_put_resource_quantity(fields["quantity"], fields["unit"])
      |> maybe_put_intent_participant(purpose, local_actor)

    object
    |> put_coordination_context()
    |> maybe_put("target", reference)
    |> Map.put("purpose", purpose)
    |> Map.put("pair:label", title)
    |> Map.put("publishes", [
      %{
        "id" => object["id"] <> "#proposed-intent",
        "type" => "ValueFlows:ProposedIntent",
        "attributedTo" => object["attributedTo"],
        "reciprocal" => false,
        "publishes" => Map.put(intent, "id", object["id"] <> "#intent")
      }
    ])
  end

  defp put_template_fields(object, "publishing", title, reference, fields) do
    object
    |> Map.put("author", fields["author"] || object["actor"])
    |> Map.put("subject", fields["subject"] || title)
    |> maybe_put("relatedLink", reference)
    |> maybe_put("resourceUrl", first_attachment_url(object) || reference)
    |> maybe_put("license", fields["license"])
    |> maybe_put("language", fields["language"])
    |> maybe_put("level", fields["level"])
    |> maybe_put("mediaType", fields["format"])
    |> maybe_put("publishedAt", fields["published_at"])
  end

  # NeoDB keeps the human-readable post compatible with general ActivityPub
  # clients while attaching machine-readable Status, Rating, and Review records
  # for catalog-aware peers. Relationship identifiers are stable fragments of
  # the immutable local object URI and therefore require no parallel database.
  defp neodb_relationships(object, title, reference, fields) do
    actor = object["attributedTo"] || object["actor"]
    published = object["published"]
    object_id = object["id"]
    source_content = get_in(object, ["source", "content"]) || object["content"]

    [
      %{
        "attributedTo" => actor,
        "content" => source_content,
        "href" => object_id <> "#review",
        "id" => object_id <> "#review",
        "mediaType" => "text/markdown",
        "name" => title,
        "published" => published,
        "type" => "Review",
        "withRegardTo" => reference
      },
      neodb_status_relationship(object_id, actor, published, reference, fields["status"]),
      neodb_rating_relationship(object_id, actor, published, reference, fields["rating"])
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp neodb_status_relationship(_object_id, _actor, _published, _reference, nil), do: nil

  defp neodb_status_relationship(object_id, actor, published, reference, status) do
    %{
      "attributedTo" => actor,
      "href" => object_id <> "#status",
      "id" => object_id <> "#status",
      "published" => published,
      "status" => status,
      "type" => "Status",
      "withRegardTo" => reference
    }
  end

  defp neodb_rating_relationship(_object_id, _actor, _published, _reference, nil), do: nil

  defp neodb_rating_relationship(object_id, actor, published, reference, rating) do
    %{
      "attributedTo" => actor,
      "best" => 10,
      "href" => object_id <> "#rating",
      "id" => object_id <> "#rating",
      "published" => published,
      "type" => "Rating",
      "value" => rating,
      "withRegardTo" => reference,
      "worst" => 1
    }
  end

  defp neodb_catalog_type("film"), do: "Movie"
  defp neodb_catalog_type("series"), do: "TVShow"
  defp neodb_catalog_type("album"), do: "Album"
  defp neodb_catalog_type("podcast"), do: "Podcast"
  defp neodb_catalog_type("performance"), do: "Performance"
  defp neodb_catalog_type("exhibition"), do: "Performance"
  defp neodb_catalog_type("game"), do: "Game"
  defp neodb_catalog_type(_category), do: "Work"

  defp maybe_put_intent_participant(intent, "request", actor),
    do: maybe_put(intent, "receiver", actor)

  defp maybe_put_intent_participant(intent, _purpose, actor),
    do: maybe_put(intent, "provider", actor)

  defp put_wanderer_tags(object, fields) do
    metric_tags =
      [
        {"category", fields["route_kind"]},
        {"difficulty", fields["difficulty"]},
        {"distance", wanderer_distance(fields["distance"], fields["distance_unit"])},
        {"duration", fields["duration"]},
        {"elevation_gain", suffix_measure(fields["elevation_gain"], "m")},
        {"elevation_loss", suffix_measure(fields["elevation_loss"], "m")}
      ]
      |> Enum.flat_map(fn
        {_name, nil} -> []
        {name, value} -> [%{"content" => value, "name" => name, "type" => "Note"}]
      end)

    existing_tags =
      object
      |> Map.get("tag", [])
      |> List.wrap()
      |> Enum.reject(fn
        %{"name" => name, "type" => "Note"} when name in @wanderer_metric_tag_names -> true
        _tag -> false
      end)

    Map.put(object, "tag", existing_tags ++ metric_tags)
  end

  defp topic_tags(nil), do: nil

  defp topic_tags(topics) when is_binary(topics) do
    topics
    |> String.split(",")
    |> Enum.map(&String.trim/1)
    |> Enum.map(&String.trim_leading(&1, "#"))
    |> Enum.map(&String.replace(&1, ~r/\s+/, "_"))
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
    |> Enum.take(12)
    |> Enum.map(&%{"type" => "Hashtag", "name" => "##{String.slice(&1, 0, 64)}"})
    |> case do
      [] -> nil
      tags -> tags
    end
  end

  defp spdx_license(nil), do: nil
  defp spdx_license(identifier), do: %{"spdx:licenseId" => identifier}

  defp model_file_format(nil), do: nil

  defp model_file_format(url) when is_binary(url) do
    extension =
      url
      |> URI.parse()
      |> Map.get(:path, "")
      |> Path.extname()
      |> String.trim_leading(".")
      |> String.upcase()

    if Regex.match?(~r/^[A-Z0-9]{1,10}$/, extension), do: extension
  rescue
    _ -> nil
  end

  defp wanderer_distance(nil, _unit), do: nil

  defp wanderer_distance(value, unit) do
    multiplier =
      case unit do
        "km" -> "1000"
        "mi" -> "1609.344"
        _unit -> "1"
      end

    value
    |> Decimal.new()
    |> Decimal.mult(multiplier)
    |> Decimal.to_string(:normal)
    |> suffix_measure("m")
  end

  defp suffix_measure(nil, _unit), do: nil
  defp suffix_measure(value, unit), do: "#{value}#{unit}"

  defp put_namespaced_fields(object, fields) do
    Enum.reduce(fields, object, fn {key, value}, result ->
      maybe_put(result, @namespace <> key, value)
    end)
  end

  defp maybe_put_location(object, nil), do: object

  defp maybe_put_location(object, location) do
    Map.put(object, "location", %{"type" => "Place", "name" => location})
  end

  defp maybe_put_route_location(object, nil, nil, nil), do: object

  defp maybe_put_route_location(object, name, latitude, longitude) do
    location =
      %{"type" => "Place"}
      |> maybe_put("name", name)
      |> maybe_put("latitude", latitude)
      |> maybe_put("longitude", longitude)

    Map.put(object, "location", location)
  end

  defp maybe_put_resource_quantity(object, nil, _unit), do: object

  defp maybe_put_resource_quantity(object, quantity, unit) do
    Map.put(object, "resourceQuantity", %{
      "hasNumericalValue" => quantity,
      "hasUnit" => unit
    })
  end

  defp prepare_fields(family, raw_fields, params, template) when is_map(raw_fields) do
    cond do
      map_size(raw_fields) > @maximum_field_count ->
        {:error, "Too many workflow fields were supplied"}

      not valid_field_keys?(raw_fields) ->
        {:error, "Workflow field names are invalid"}

      true ->
        defaults = Map.get(template, :defaults, Map.get(@default_fields, family, %{}))

        fields =
          defaults
          |> Map.merge(legacy_fields(family, params))
          |> Map.merge(string_key_map(raw_fields))

        with {:ok, fields} <- validate_fields(family, fields) do
          {:ok, normalize_workflow_fields(family, fields)}
        end
    end
  end

  defp prepare_fields(family, nil, params, template),
    do: prepare_fields(family, %{}, params, template)

  defp prepare_fields(_family, _fields, _params, _template),
    do: {:error, "Workflow fields must be an object"}

  defp validate_fields(family, fields) do
    specs = Map.fetch!(@field_specs, family)

    Enum.reduce_while(fields, {:ok, %{}}, fn {key, value}, {:ok, validated} ->
      case Map.fetch(specs, key) do
        {:ok, spec} ->
          case validate_field(key, value, spec) do
            {:ok, nil} -> {:cont, {:ok, validated}}
            {:ok, normalized} -> {:cont, {:ok, Map.put(validated, key, normalized)}}
            {:error, _reason} = error -> {:halt, error}
          end

        :error ->
          {:halt, {:error, "#{humanize_field(key)} is not supported for this workflow"}}
      end
    end)
  end

  # Flohmarkt presents selling, giving away, and wanted ads as user choices.
  # The wire protocol still represents the first two as offers and the last as
  # a request. A zero price is added only for an explicitly shared giveaway,
  # because stock Flohmarkt requires a price and currency for imported items.
  #
  # Coordinates are an interoperability detail rather than an authoring field.
  # A client may obtain them from a map or device location, but this boundary
  # reduces them to an approximate area and discards them unless the author has
  # explicitly enabled marketplace delivery. This keeps privacy independent of
  # the particular frontend used to create the listing.
  defp normalize_workflow_fields("markets", fields) do
    fields =
      case fields["listing_mode"] do
        "giveaway" ->
          fields = Map.put(fields, "listing_type", "offer")

          if fields["share_with_marketplaces"] == true do
            Map.put(fields, "price", "0.00")
          else
            fields
            |> Map.delete("price")
            |> Map.delete("currency")
          end

        "wanted" ->
          fields
          |> Map.put("listing_type", "request")
          |> Map.put("share_with_marketplaces", false)

        "sell" ->
          Map.put(fields, "listing_type", "offer")

        _other ->
          fields
      end

    normalize_marketplace_coordinates(fields)
  end

  defp normalize_workflow_fields(_family, fields), do: fields

  defp normalize_marketplace_coordinates(%{"share_with_marketplaces" => true} = fields) do
    fields
    |> round_marketplace_coordinate("latitude")
    |> round_marketplace_coordinate("longitude")
  end

  defp normalize_marketplace_coordinates(fields),
    do: Map.drop(fields, ["latitude", "longitude"])

  defp round_marketplace_coordinate(fields, key) do
    case Map.fetch(fields, key) do
      {:ok, value} ->
        rounded = value |> Decimal.new() |> Decimal.round(2) |> Decimal.to_string(:normal)
        Map.put(fields, key, rounded)

      :error ->
        fields
    end
  end

  # An object-shaped field bag does not imply scalar values. Check strings
  # before Unicode helpers and restrict each conversion to its declared type.
  defp validate_field(key, value, spec) do
    cond do
      is_binary(value) and not valid_text?(value) ->
        {:error, "#{humanize_field(key)} is invalid"}

      is_binary(value) and byte_size(value) > @maximum_numeric_field_bytes and
          numeric_field?(spec) ->
        {:error, "#{humanize_field(key)} is invalid"}

      true ->
        validate_field_value(key, value, spec)
    end
  end

  defp valid_field_keys?(fields) do
    Enum.all?(fields, fn
      {key, _value} when is_binary(key) -> valid_text?(key)
      {key, _value} when is_atom(key) -> true
      _entry -> false
    end)
  end

  defp numeric_field?({:integer, _minimum, _maximum}), do: true
  defp numeric_field?({:decimal, _digits, _decimals}), do: true
  defp numeric_field?({:decimal_range, _digits, _decimals, _minimum, _maximum}), do: true
  defp numeric_field?(:book_rating), do: true
  defp numeric_field?(_spec), do: false

  defp validate_field_value(_key, nil, _spec), do: {:ok, nil}
  defp validate_field_value(_key, "", _spec), do: {:ok, nil}

  defp validate_field_value(key, value, {:text, maximum}) when is_binary(value) do
    validate_optional_text(value, humanize_field(key), maximum)
  end

  defp validate_field_value(key, value, {:enum, allowed}) when is_binary(value) do
    normalized = value |> to_string() |> String.trim() |> String.downcase()

    if normalized in allowed,
      do: {:ok, normalized},
      else: {:error, "#{humanize_field(key)} is not supported"}
  end

  defp validate_field_value(key, value, {:integer, minimum, maximum}) when is_integer(value) do
    if value >= minimum and value <= maximum,
      do: {:ok, value},
      else: {:error, "#{humanize_field(key)} must be between #{minimum} and #{maximum}"}
  end

  defp validate_field_value(key, value, {:integer, minimum, maximum}) when is_binary(value) do
    case Integer.parse(value) do
      {integer, ""} when integer >= minimum and integer <= maximum -> {:ok, integer}
      _result -> {:error, "#{humanize_field(key)} must be between #{minimum} and #{maximum}"}
    end
  end

  defp validate_field_value(key, value, {:decimal, digits, decimals})
       when is_binary(value) or is_number(value) do
    value = value |> to_string() |> String.trim()
    pattern = Regex.compile!("^\\d{1,#{digits}}(?:\\.\\d{1,#{decimals}})?$")

    if Regex.match?(pattern, value),
      do: {:ok, value},
      else: {:error, "#{humanize_field(key)} must be a positive number"}
  end

  defp validate_field_value(_key, value, :book_rating)
       when is_binary(value) or is_number(value) do
    case Float.parse(to_string(value)) do
      {rating, ""}
      when rating >= 1.0 and rating <= 5.0 and trunc(rating * 2) == rating * 2 ->
        {:ok, rating}

      _ ->
        {:error, "Rating must be between 1 and 5 in half-star steps"}
    end
  end

  defp validate_field_value(
         key,
         value,
         {:decimal_range, integer_digits, decimals, minimum, maximum}
       )
       when is_binary(value) or is_number(value) do
    value = value |> to_string() |> String.trim()
    pattern = Regex.compile!("^-?\\d{1,#{integer_digits}}(?:\\.\\d{1,#{decimals}})?$")

    with true <- Regex.match?(pattern, value),
         {decimal, ""} <- Decimal.parse(value),
         true <- Decimal.compare(decimal, Decimal.new(minimum)) in [:gt, :eq],
         true <- Decimal.compare(decimal, Decimal.new(maximum)) in [:lt, :eq] do
      {:ok, value}
    else
      _result -> {:error, "#{humanize_field(key)} must be between #{minimum} and #{maximum}"}
    end
  end

  defp validate_field_value(_key, value, :url), do: validate_reference(value)

  defp validate_field_value(key, values, {:urls, maximum})
       when is_list(values) and length(values) <= maximum do
    Enum.reduce_while(values, {:ok, []}, fn value, {:ok, collected} ->
      case validate_field(key, value, :url) do
        {:ok, uri} when is_binary(uri) -> {:cont, {:ok, collected ++ [uri]}}
        _ -> {:halt, {:error, "#{humanize_field(key)} contains an invalid reference"}}
      end
    end)
  end

  defp validate_field_value(key, value, :date) when is_binary(value) do
    case Date.from_iso8601(String.trim(value)) do
      {:ok, date} -> {:ok, Date.to_iso8601(date)}
      _error -> {:error, "#{humanize_field(key)} must be a valid date"}
    end
  end

  defp validate_field_value(key, value, :datetime) when is_binary(value) do
    value = String.trim(value)

    case DateTime.from_iso8601(value) do
      {:ok, datetime, _offset} -> {:ok, DateTime.to_iso8601(datetime)}
      _error -> validate_naive_datetime(key, value)
    end
  end

  defp validate_field_value(_key, value, :boolean) when is_boolean(value), do: {:ok, value}

  defp validate_field_value(key, value, :currency) when is_binary(value) do
    currency = value |> String.trim() |> String.upcase()

    if Regex.match?(~r/^[A-Z]{3}$/, currency),
      do: {:ok, currency},
      else: {:error, "#{humanize_field(key)} must be a three-letter code"}
  end

  defp validate_field_value(key, value, :isbn) when is_binary(value) do
    isbn =
      value
      |> String.trim()
      |> String.replace(~r/[\s-]/u, "")
      |> String.upcase()

    if byte_size(value) <= 24 and Pleroma.Web.ActivityPub.NativeCatalog.valid_isbn?(isbn) do
      {:ok, isbn}
    else
      {:error, "#{humanize_field(key)} must be a valid ISBN-10 or ISBN-13"}
    end
  end

  defp validate_field_value(key, _value, _spec), do: {:error, "#{humanize_field(key)} is invalid"}

  defp validate_naive_datetime(key, value) do
    case NaiveDateTime.from_iso8601(value) do
      {:ok, datetime} -> {:ok, NaiveDateTime.to_iso8601(datetime)}
      _error -> {:error, "#{humanize_field(key)} must be a valid date and time"}
    end
  end

  defp validate_workflow("markets", fields, _reference, _media_ids) do
    cond do
      fields["share_with_marketplaces"] == true and fields["listing_type"] != "offer" ->
        {:error, "Only public offers can be shared with connected marketplaces"}

      fields["share_with_marketplaces"] == true and
          (is_nil(fields["price"]) or is_nil(fields["currency"])) ->
        {:error, "Price and currency are required for connected marketplaces"}

      fields["share_with_marketplaces"] == true and
          (is_nil(fields["latitude"]) or is_nil(fields["longitude"])) ->
        {:error, "An approximate location is required for connected marketplaces"}

      fields["price"] && is_nil(fields["currency"]) ->
        {:error, "Currency is required when a price is supplied"}

      fields["currency"] && is_nil(fields["price"]) ->
        {:error, "Price is required when a currency is supplied"}

      true ->
        :ok
    end
  end

  defp validate_workflow("models", _fields, nil, []),
    do: {:error, "Upload a model file or provide its canonical download page"}

  defp validate_workflow("routes", _fields, nil, []),
    do: {:error, "Upload a GPX track or provide the canonical route page"}

  defp validate_workflow("publishing", _fields, nil, []),
    do: {:error, "Upload the publication or provide its canonical document page"}

  defp validate_workflow(
         "coordination",
         %{"response_kind" => "commitment"},
         reference,
         _media_ids
       )
       when is_binary(reference),
       do: :ok

  defp validate_workflow("coordination", %{"resource" => resource}, _reference, _media_ids)
       when is_binary(resource),
       do: :ok

  defp validate_workflow("coordination", _fields, _reference, _media_ids),
    do: {:error, "Resource or help being offered or requested is required"}

  defp validate_workflow(
         "software",
         %{"state" => _state, "repository" => repository},
         nil,
         _media_ids
       )
       when is_binary(repository),
       do: :ok

  defp validate_workflow("software", %{"state" => _state}, nil, _media_ids),
    do: {:error, "Choose the project repository or provide the project object URL"}

  defp validate_workflow("audio", fields, _reference, media_ids) do
    cond do
      media_ids == [] -> {:error, "Upload the media file before publishing"}
      is_nil(fields["artist"]) -> {:error, "Artist or show is required"}
      true -> :ok
    end
  end

  defp validate_workflow(
         "photo",
         %{"smithereen_kind" => "album", "target_actor" => target},
         _reference,
         _media_ids
       ) do
    case User.get_cached_by_ap_id(target) do
      %User{local: false} -> :ok
      _other -> {:error, "Choose a cached remote account to share this album with"}
    end
  end

  defp validate_workflow(
         "photo",
         %{"smithereen_kind" => "album"},
         _reference,
         _media_ids
       ),
       do: :ok

  defp validate_workflow("groups", %{"target_group" => target}, _reference, _media_ids) do
    if smithereen_group_target(target) do
      :ok
    else
      {:error, "Choose a cached remote group that can receive board topics"}
    end
  end

  defp validate_workflow("groups", _fields, _reference, _media_ids),
    do: {:error, "Choose the remote group where the topic belongs"}

  defp validate_workflow(family, _fields, _reference, []) when family in ~w[audio video photo],
    do: {:error, "Upload the media file before publishing"}

  defp validate_workflow("bookmarks", %{"url" => url}, _reference, _media_ids)
       when is_binary(url),
       do: :ok

  defp validate_workflow("bookmarks", _fields, _reference, _media_ids),
    do: {:error, "Web address is required"}

  defp validate_workflow("books", %{"book_action" => action} = fields, reference, media_ids)
       when action in ~w[author work edition] do
    BookCatalogue.validate("books", fields, reference, media_ids)
  end

  defp validate_workflow("books", fields, reference, _media_ids) when is_binary(reference) do
    if BookShelfEntry.federatable_book_uri?(reference) do
      validate_book_action(fields)
    else
      {:error, "Choose a federated BookWyrm book or edition before sharing reading activity"}
    end
  end

  defp validate_workflow("books", _fields, _reference, _media_ids),
    do: {:error, "Choose a federated BookWyrm book or edition before sharing reading activity"}

  defp validate_workflow("culture", _fields, reference, _media_ids)
       when is_binary(reference) do
    if NeoDBActivityDiscovery.federatable_catalog_uri?(reference) do
      :ok
    else
      {:error, "Choose a federated NeoDB catalog item before tracking or reviewing it"}
    end
  end

  defp validate_workflow("culture", _fields, _reference, _media_ids),
    do: {:error, "Choose a federated NeoDB catalog item before tracking or reviewing it"}

  defp validate_workflow(_family, _fields, _reference, _media_ids), do: :ok

  # ActivityDraft has resolved the caller's media IDs at this point. An image
  # can illustrate a model, but it cannot be the model's downloadable resource.
  defp validate_model_resource("models", nil, object) do
    if model_attachment_url(object) do
      :ok
    else
      {:error, "Upload a model file or provide its canonical download page"}
    end
  end

  defp validate_model_resource(_family, _reference, _object), do: :ok

  # A participant response is resolved from a cached object the responder may
  # already see. The public endpoint never accepts an organizer actor, Intent
  # identifier, or audience from the browser. This prevents a crafted request
  # from turning the coordination form into an arbitrary direct-message or
  # JSON-LD delivery primitive.
  defp validate_coordination_source(
         %User{} = user,
         "coordination",
         %{"response_kind" => "commitment"} = fields,
         reference
       ) do
    case Activity.get_create_by_object_ap_id_with_object(reference) do
      %Activity{} = activity ->
        if Visibility.visible_for_user?(activity, user) do
          coordination_source(activity, user, fields)
        else
          {:error, "Choose a visible offer or request"}
        end

      _ ->
        {:error, "Choose a visible offer or request"}
    end
  end

  defp validate_coordination_source(_user, _family, _fields, _reference), do: {:ok, nil}

  defp coordination_source(%Activity{} = activity, %User{} = user, fields) do
    with %Object{data: %{} = data} <- Object.normalize(activity, fetch: false),
         true <- coordination_proposal?(data),
         object_id when is_binary(object_id) <- data["id"],
         actor when is_binary(actor) <- coordination_actor(data, activity),
         false <- actor == user.ap_id,
         {:ok, terms} <- CoordinationResponse.terms(data),
         {:ok, quantity} <- CoordinationResponse.quantity(terms.quantity, fields["quantity"]) do
      {:ok,
       %{
         actor: actor,
         data: data,
         intent: terms.intent,
         intent_id: terms.intent["id"],
         object_id: object_id,
         purpose: terms.purpose || "offer",
         quantity: quantity
       }}
    else
      true -> {:error, "You cannot respond to your own coordination item"}
      {:error, _reason} = error -> error
      _ -> {:error, "Choose a visible offer or request"}
    end
  end

  defp coordination_proposal?(data) do
    types = List.wrap(data["type"])

    Enum.any?(types, &(&1 in @coordination_proposal_types))
  end

  defp coordination_actor(data, activity) do
    coordination_actor_id(data["actor"]) ||
      coordination_actor_id(data["attributedTo"]) ||
      coordination_actor_id(activity.actor)
  end

  defp coordination_actor_id(value) when is_binary(value), do: value
  defp coordination_actor_id(%{"id" => value}) when is_binary(value), do: value

  defp coordination_actor_id(values) when is_list(values),
    do: Enum.find_value(values, &coordination_actor_id/1)

  defp coordination_actor_id(_value), do: nil

  # Direct is valid only for this server-addressed response workflow. Older
  # clients may still send private; both paths emit only to the organizer.
  defp validate_coordination_visibility(%{"response_kind" => "commitment"}, "direct"),
    do: {:ok, "direct"}

  defp validate_coordination_visibility(_fields, visibility), do: validate_visibility(visibility)

  defp coordination_visibility(%{"response_kind" => "commitment"}, _visibility), do: "direct"
  defp coordination_visibility(_fields, visibility), do: visibility

  defp coordination_recipients(%{actor: actor}) when is_binary(actor), do: [actor]
  defp coordination_recipients(_source), do: []

  defp put_coordination_commitment(object, %{actor: actor} = source) do
    intent = source.intent
    source_data = source.data
    responder = object["actor"] || object["attributedTo"]

    {provider, receiver} =
      case source.purpose do
        "request" -> {responder, actor}
        _offer -> {actor, responder}
      end

    object
    |> put_coordination_context()
    |> Map.put("context", source.object_id)
    |> Map.put("inReplyTo", source.object_id)
    |> Map.put("target", source.object_id)
    |> Map.put("provider", provider)
    |> Map.put("receiver", receiver)
    |> Map.put("state", "committed")
    |> Map.put("to", [actor])
    |> Map.put("cc", [])
    |> Map.put("indexable", false)
    |> Map.put("discoverable", false)
    |> maybe_put("satisfies", maybe_list(source.intent_id))
    |> maybe_put("action", intent["action"] || source_data["action"] || "transfer")
    |> maybe_put("resource", intent["resource"] || source_data["resource"])
    |> maybe_put("resourceQuantity", source.quantity)
    |> maybe_put("hasEnd", intent["hasEnd"] || source_data["hasEnd"])
    |> maybe_put("skills", intent["skills"] || source_data["skills"])
    |> maybe_put("location", intent["location"] || source_data["location"])
    |> Map.delete("publishes")
  end

  defp put_coordination_commitment(object, _source), do: object

  defp maybe_list(value) when is_binary(value) and value != "", do: [value]
  defp maybe_list(_value), do: nil

  defp validate_book_action(%{"book_action" => "quote", "quote" => quote})
       when is_binary(quote) and byte_size(quote) > 0,
       do: :ok

  defp validate_book_action(%{"book_action" => "quote"}),
    do: {:error, "A quoted passage is required"}

  defp validate_book_action(%{"book_action" => action}) when action in ~w[review comment], do: :ok

  defp validate_book_action(_fields), do: {:error, "Book activity is not supported"}

  defp validate_media_ids(nil), do: {:ok, []}
  defp validate_media_ids([]), do: {:ok, []}

  defp validate_media_ids(ids) when is_list(ids) and length(ids) <= @maximum_media_count do
    if Enum.all?(ids, &(is_binary(&1) and byte_size(&1) in 1..255)) do
      {:ok, Enum.uniq(ids)}
    else
      {:error, "Media identifiers are invalid"}
    end
  end

  defp validate_media_ids(_ids), do: {:error, "At most four uploaded files may be attached"}

  defp validate_template(value) when is_binary(value) do
    template_key = String.trim(value)

    case Map.fetch(@templates, template_key) do
      {:ok, template} -> {:ok, Map.get(template, :family, template_key), template}
      :error -> {:error, "Unsupported native object template"}
    end
  end

  defp validate_template(_value), do: {:error, "A native object template is required"}

  defp validate_required_text(value, label, maximum) when is_binary(value) do
    if valid_text?(value) do
      value = String.trim(value)

      cond do
        value == "" -> {:error, "#{label} is required"}
        is_integer(maximum) and String.length(value) > maximum -> {:error, "#{label} is too long"}
        true -> {:ok, value}
      end
    else
      {:error, "#{label} is invalid"}
    end
  end

  defp validate_required_text(_value, label, _maximum), do: {:error, "#{label} is required"}

  defp validate_reference(nil), do: {:ok, nil}
  defp validate_reference(""), do: {:ok, nil}

  defp validate_reference(value) when is_binary(value) do
    with true <- valid_text?(value),
         value <- String.trim(value),
         true <- byte_size(value) <= @maximum_reference_length,
         uri <- URI.parse(value),
         true <-
           uri.scheme in ["http", "https"] and is_binary(uri.host) and uri.host != "" and
             is_nil(uri.userinfo) do
      {:ok, value}
    else
      _invalid -> {:error, "Reference URL must be an absolute HTTP or HTTPS URL"}
    end
  rescue
    URI.Error -> {:error, "Reference URL must be an absolute HTTP or HTTPS URL"}
  end

  defp validate_reference(_value),
    do: {:error, "Reference URL must be an absolute HTTP or HTTPS URL"}

  defp validate_optional_text(nil, _label, _maximum), do: {:ok, nil}

  defp validate_optional_text(value, label, maximum) when is_binary(value) do
    if valid_text?(value) do
      value = String.trim(value)

      cond do
        value == "" -> {:ok, nil}
        String.length(value) > maximum -> {:error, "#{label} is too long"}
        true -> {:ok, value}
      end
    else
      {:error, "#{label} is invalid"}
    end
  end

  defp validate_optional_text(_value, label, _maximum), do: {:error, "#{label} is invalid"}

  # JSON permits NUL, but PostgreSQL JSONB does not. Local authoring also has
  # direct callers, so reject invalid UTF-8 before formatting. Do not silently
  # strip bytes or change the reference identities supplied by the author.
  defp valid_text?(value), do: String.valid?(value) and JSONSafety.storable?(value)

  defp validate_visibility(nil), do: {:ok, "public"}
  defp validate_visibility(""), do: {:ok, "public"}

  defp validate_visibility(value) when is_binary(value) do
    value = String.trim(value)

    if value in @visibility_values,
      do: {:ok, value},
      else: {:error, "Visibility is not supported"}
  end

  defp validate_visibility(_value), do: {:error, "Visibility is not supported"}

  # PeerTube models a video channel as a Group actor. The public Worlds API
  # accepts the local database identifier selected by the ordinary channel
  # picker, resolves it server-side, and requires manager authority before the
  # group can become the video's federation target. Actor URLs remain an
  # implementation detail and cannot be supplied as arbitrary attribution.
  defp validate_video_channel(%User{} = user, "video", value) when is_binary(value) do
    case String.trim(value) do
      "" ->
        {:error, "Choose a video channel"}

      identifier ->
        with {:ok, %User{actor_type: "Group", local: true} = group} <-
               FederatedTarget.resolve_group(identifier),
             :ok <- GroupMembership.require_manager(user, group) do
          {:ok, group}
        else
          {:error, :forbidden} ->
            {:error, "Only a channel owner or moderator can publish videos to that channel"}

          _ ->
            {:error, "Choose a local video channel"}
        end
    end
  end

  defp validate_video_channel(_user, "video", _value), do: {:error, "Choose a video channel"}
  defp validate_video_channel(_user, _family, _value), do: {:ok, nil}

  defp validate_audio_library(%User{} = user, "audio", value) when is_binary(value) do
    case String.trim(value) do
      "" ->
        {:error, "Choose a music library"}

      identifier ->
        case AudioLibrary.get_owned(user, identifier) do
          {:ok, library} ->
            {:ok, library}

          {:error, :forbidden} ->
            {:error, "Only the library owner can publish audio to that library"}

          _ ->
            {:error, "Choose one of your music libraries"}
        end
    end
  end

  defp validate_audio_library(_user, "audio", _value), do: {:error, "Choose a music library"}
  defp validate_audio_library(_user, _family, _value), do: {:ok, nil}

  defp put_audio_library(object, %User{actor_type: "Library"} = library) do
    object
    |> Map.put("library", library.ap_id)
    |> Map.put("libraryName", library.name)
    |> Map.update("cc", [library.follower_address], fn cc ->
      Enum.uniq(List.wrap(cc) ++ [library.follower_address])
    end)
  end

  defp put_audio_library(object, _library), do: object

  defp put_audio_library_delivery(
         %{"object" => %{} = object} = activity_data,
         %User{actor_type: "Library"} = library
       ) do
    # Create validation requires matching object and envelope audiences. Keep
    # blind routing internal to both, then strip it during outgoing rendering.
    # Resolve membership for each revision rather than retaining subscribers
    # from the previous object after they have unfollowed the library.
    followers = AudioLibrary.delivery_actor_ids(library)

    activity_data
    |> put_funkwhale_context()
    |> Map.put("bcc", followers)
    |> Map.put("object", Map.put(object, "bcc", followers))
  end

  defp put_audio_library_delivery(create_data, _library), do: create_data

  defp put_native_update_delivery(update_data, "audio", original) do
    case Map.get(original, "library") do
      library_id when is_binary(library_id) ->
        case User.get_cached_by_ap_id(library_id) do
          %User{actor_type: "Library"} = library ->
            put_audio_library_delivery(update_data, library)

          _ ->
            put_funkwhale_context(update_data)
        end

      _ ->
        put_funkwhale_context(update_data)
    end
  end

  defp put_native_update_delivery(update_data, _family, _original), do: update_data

  defp put_funkwhale_context(data) do
    context =
      data
      |> Map.get("@context", "https://www.w3.org/ns/activitystreams")
      |> List.wrap()
      |> Kernel.++(["https://funkwhale.audio/ns"])
      |> Enum.uniq()

    Map.put(data, "@context", context)
  end

  defp put_coordination_context(data) do
    context =
      data
      |> Map.get("@context", "https://www.w3.org/ns/activitystreams")
      |> List.wrap()
      |> Kernel.++([@coordination_context])
      |> Enum.uniq()

    Map.put(data, "@context", context)
  end

  defp audio_links(nil, _object), do: nil

  defp audio_links(url, object) when is_binary(url) do
    [
      %{
        "type" => "Link",
        "href" => url,
        "mediaType" => first_attachment_media_type(object) || "audio/mpeg"
      }
    ]
  end

  # PeerTube imports a Video only when it has a direct rendition with explicit
  # dimensions and size. Upload analysis supplies these values when ffprobe can
  # read them; zero remains an honest unknown value accepted by its validator.
  defp native_video_links(nil, _object), do: nil

  defp native_video_links(url, object) when is_binary(url) do
    [
      %{
        "type" => "Link",
        "href" => url,
        "mediaType" => first_attachment_media_type(object) || "video/mp4",
        "height" => first_attachment_link_value(object, "height") || 0,
        "size" => first_attachment_value(object, "size") || 0
      }
    ]
  end

  defp native_video_duration(object) do
    case first_attachment_value(object, "duration") do
      "PT" <> _rest = duration -> duration
      _value -> "PT0S"
    end
  end

  defp native_video_uuid(id) when is_binary(id) do
    candidate = id |> URI.parse() |> Map.get(:path, "") |> Path.basename()

    case Ecto.UUID.cast(candidate) do
      {:ok, uuid} -> uuid
      :error -> Ecto.UUID.generate()
    end
  rescue
    _error -> Ecto.UUID.generate()
  end

  defp native_video_uuid(_id), do: Ecto.UUID.generate()

  # A thumbnail is mandatory in PeerTube's wire contract. The instance favicon
  # is a real, locally served image and is a safe fallback until an optional
  # cover image or generated video frame is available.
  defp native_video_icon do
    %{
      "type" => "Image",
      "url" => Endpoint.url() <> "/favicon.png",
      "mediaType" => "image/png",
      "width" => 0,
      "height" => 0
    }
  end

  defp remote_identifier(nil), do: nil
  defp remote_identifier(value), do: %{"identifier" => value}

  defp first_attachment_value(%{"attachment" => [attachment | _]}, key)
       when is_map(attachment),
       do: attachment[key]

  defp first_attachment_value(_object, _key), do: nil

  defp first_attachment_link_value(%{"attachment" => [%{"url" => urls} | _]}, key) do
    Enum.find_value(List.wrap(urls), fn
      link when is_map(link) -> link[key]
      _value -> nil
    end)
  end

  defp first_attachment_link_value(_object, _key), do: nil

  defp first_attachment_media_type(%{"attachment" => [%{"mediaType" => media_type} | _]})
       when is_binary(media_type),
       do: media_type

  defp first_attachment_media_type(_object), do: nil

  defp put_video_channel_name(fields, %User{name: name}) when is_binary(name) do
    Map.put(fields, "channel", name)
  end

  defp put_video_channel_name(fields, _video_channel), do: fields

  defp legacy_fields(family, params) do
    detail = param(params, :detail)
    secondary = param(params, :secondary)

    case family do
      "audio" -> compact_map(%{"artist" => detail, "album" => secondary})
      "video" -> compact_map(%{"category" => detail, "channel" => secondary})
      "longform" -> compact_map(%{"byline" => detail})
      "photo" -> compact_map(%{"album" => detail, "location" => secondary})
      "books" -> compact_map(%{"rating" => detail})
      "bookmarks" -> compact_map(%{"url" => detail})
      "software" -> compact_map(%{"state" => detail})
      "models" -> compact_map(%{"version" => detail})
      "markets" -> compact_map(%{"price" => detail, "currency" => secondary})
      "games" -> compact_map(%{"state" => detail})
      "routes" -> compact_map(%{"distance" => detail, "difficulty" => secondary})
      "culture" -> compact_map(%{"category" => detail})
      "coordination" -> compact_map(%{"purpose" => detail})
      "publishing" -> compact_map(%{"license" => detail})
      _family -> %{}
    end
  end

  defp primary_detail("audio", fields), do: fields["artist"]
  defp primary_detail("video", fields), do: fields["category"]
  defp primary_detail("longform", fields), do: fields["byline"]
  defp primary_detail("photo", fields), do: fields["album"]
  defp primary_detail("books", fields), do: fields["rating"] || fields["book_action"]
  defp primary_detail("bookmarks", fields), do: fields["url"]
  defp primary_detail("software", fields), do: fields["project_status"] || fields["state"]
  defp primary_detail("models", fields), do: fields["version"]
  defp primary_detail("markets", fields), do: fields["price"]
  defp primary_detail("games", fields), do: fields["state"]
  defp primary_detail("routes", fields), do: fields["distance"]
  defp primary_detail("culture", fields), do: fields["status"] || fields["category"]

  defp primary_detail("coordination", fields),
    do: fields["response_kind"] || fields["purpose"]

  defp primary_detail("publishing", fields), do: fields["license"]
  defp primary_detail(_family, _fields), do: nil

  defp secondary_detail("markets", fields), do: fields["currency"]
  defp secondary_detail("routes", fields), do: fields["difficulty"]
  defp secondary_detail("audio", fields), do: fields["album"]
  defp secondary_detail("video", fields), do: fields["channel"]
  defp secondary_detail("photo", fields), do: fields["location"]
  defp secondary_detail(_family, _fields), do: nil

  defp first_attachment_url(%{"attachment" => attachments}), do: attachment_url(attachments)
  defp first_attachment_url(_object), do: nil

  defp model_attachment_url(%{"attachment" => attachments}) do
    Enum.find_value(List.wrap(attachments), fn attachment ->
      url = attachment_url(attachment)

      if model_file_url?(url) or model_media_type?(attachment), do: url
    end)
  end

  defp model_attachment_url(_object), do: nil

  defp model_file_url?(url) when is_binary(url) do
    extension = url |> URI.parse() |> Map.get(:path, "") |> Path.extname() |> String.downcase()
    extension in ~w[.3mf .glb .gltf .obj .step .stl .stp .zip]
  rescue
    _ -> false
  end

  defp model_file_url?(_url), do: false

  defp model_media_type?(%{"mediaType" => media_type}) when is_binary(media_type) do
    String.starts_with?(String.downcase(media_type), "model/") or
      String.downcase(media_type) in [
        "application/zip",
        "application/vnd.ms-package.3dmanufacturing-3dmodel+xml"
      ]
  end

  defp model_media_type?(_attachment), do: false

  defp route_attachment_url(%{"attachment" => attachments}) do
    Enum.find_value(List.wrap(attachments), fn attachment ->
      url = attachment_url(attachment)
      if route_file_url?(url), do: url
    end)
  end

  defp route_attachment_url(_object), do: nil

  defp route_file_url?(url) when is_binary(url) do
    extension = url |> URI.parse() |> Map.get(:path, "") |> Path.extname() |> String.downcase()
    extension in ~w[.fit .gpx .kml .tcx]
  rescue
    _ -> false
  end

  defp route_file_url?(_url), do: false

  # Stock Wanderer only recognizes this exact historical media type when it
  # downloads a remote GPX file into native Trail state. Normalize a matching
  # uploaded Document and add one for direct GPX references when no attachment
  # exists, while leaving images and non-GPX route formats untouched.
  defp put_wanderer_gpx_attachment(object, resource_url) when is_binary(resource_url) do
    if gpx_route_file_url?(resource_url) do
      attachments = List.wrap(object["attachment"])

      matching_attachment? =
        Enum.any?(attachments, fn attachment -> attachment_url(attachment) == resource_url end)

      attachments =
        Enum.map(attachments, fn
          %{} = attachment ->
            if attachment_url(attachment) == resource_url do
              attachment
              |> Map.put("type", "Document")
              |> Map.put("mediaType", "application/xml+gpx")
            else
              attachment
            end

          attachment ->
            attachment
        end)

      attachments =
        if matching_attachment? do
          attachments
        else
          attachments ++
            [
              %{
                "type" => "Document",
                "mediaType" => "application/xml+gpx",
                "url" => resource_url
              }
            ]
        end

      Map.put(object, "attachment", attachments)
    else
      object
    end
  end

  defp put_wanderer_gpx_attachment(object, _resource_url), do: object

  defp gpx_route_file_url?(url) when is_binary(url) do
    url
    |> URI.parse()
    |> Map.get(:path, "")
    |> Path.extname()
    |> String.downcase()
    |> Kernel.==(".gpx")
  rescue
    _ -> false
  end

  defp gpx_route_file_url?(_url), do: false

  defp attachment_url(values) when is_list(values), do: Enum.find_value(values, &attachment_url/1)
  defp attachment_url(%{"href" => href}) when is_binary(href), do: href
  defp attachment_url(%{"url" => url}), do: attachment_url(url)
  defp attachment_url(%{"id" => id}) when is_binary(id), do: id
  defp attachment_url(value) when is_binary(value), do: value
  defp attachment_url(_value), do: nil

  defp join_measure(nil, _unit), do: nil
  defp join_measure(value, nil), do: value
  defp join_measure(value, unit), do: "#{value} #{unit}"

  defp compact_map(map) do
    Map.reject(map, fn {_key, value} -> is_nil(value) or value == "" end)
  end

  defp string_key_map(map) do
    Map.new(map, fn
      {key, value} when is_atom(key) -> {Atom.to_string(key), value}
      {key, value} -> {to_string(key), value}
    end)
  end

  defp humanize_field(key) do
    key
    |> to_string()
    |> String.replace("_", " ")
    |> String.capitalize()
  end

  defp param(params, key), do: Map.get(params, key, Map.get(params, Atom.to_string(key)))

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, _key, ""), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)
end

# end of lib/pleroma/web/activity_pub/native_object.ex
