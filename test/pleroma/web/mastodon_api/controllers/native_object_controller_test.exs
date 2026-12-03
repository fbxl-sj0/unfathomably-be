# Unfathomably BE
# ----------------
#
# File: native_object_controller_test.exs
#
# Purpose:
#   Cover the author-facing native-object discovery API contract.
#
# Responsibilities:
#   - prove connector state is OAuth protected
#   - prove marketplace readiness does not disclose configured peer URLs
#
# This file intentionally does not contact remote marketplace servers.

defmodule Pleroma.Web.MastodonAPI.NativeObjectControllerTest do
  use Pleroma.Web.ConnCase

  import Ecto.Query
  import Pleroma.Factory

  alias Pleroma.Web.ActivityPub.ObjectView

  require Pleroma.Constants

  @moduletag needs_streamer: true

  setup do
    Mox.stub_with(Pleroma.UnstubbedConfigMock, Pleroma.Config)
    clear_config([:instance, :federating], true)
    :ok
  end

  describe "GET /api/v1/discovery/native-objects/connectors" do
    setup do: oauth_access(["read:search"])

    test "returns privacy-preserving marketplace readiness metadata", %{conn: conn} do
      response =
        conn
        |> get("/api/v1/discovery/native-objects/connectors")
        |> json_response(200)

      assert %{
               "marketplace" => %{
                 "connected_peers" => 0,
                 "ready" => false,
                 "requirements" => ["public_offer", "price", "currency", "approximate_location"],
                 "service_actor" => service_actor
               }
             } = response

      assert service_actor =~ "/users/instance"
      refute Map.has_key?(response["marketplace"], "peers")
      assert response["marketplace"]["pending_peers"] == 0
      assert response["marketplace"]["unavailable_peers"] == 0
    end
  end

  describe "GET /api/v1/discovery/native-objects/resolve" do
    setup do: oauth_access(["read:search"])

    test "reopens a locally authored public offer by its object URL", %{
      conn: conn,
      user: user
    } do
      token = insert(:oauth_token, user: user, scopes: ["read:search", "write:statuses"])

      created =
        conn
        |> assign(:token, token)
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A spare drill is available for a local loan.",
          "fields" => %{
            "flow_action" => "use",
            "purpose" => "offer",
            "resource" => "Spare drill"
          },
          "template" => "coordination",
          "title" => "Share a spare drill",
          "visibility" => "public"
        })
        |> json_response(200)

      resolved =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> get("/api/v1/discovery/native-objects/resolve", %{"q" => created["uri"]})
        |> json_response(200)

      assert resolved["result_type"] == "status"
      assert resolved["status"]["id"] == created["id"]
      assert resolved["status"]["uri"] == created["uri"]
    end

    test "resolves a public native resource stored as a remote actor", %{conn: conn} do
      model_url = "https://manyfold.example/federation/actors/pocket-robot"

      insert(:user,
        actor_extensions: %{
          "f3di:concreteType" => "3DModel",
          "preferredUsername" => "pocket-robot",
          "to" => [Pleroma.Constants.as_public()]
        },
        actor_type: "Service",
        ap_id: model_url,
        invisible: true,
        local: false,
        name: "Pocket robot",
        nickname: "pocket-robot@manyfold.example"
      )

      response =
        conn
        |> get("/api/v1/discovery/native-objects/resolve", %{"q" => model_url})
        |> json_response(200)

      assert response["result_type"] == "resource"
      assert response["resource"]["family"] == "models"
      assert response["resource"]["title"] == "Pocket robot"

      assert response["resource"]["canonical_url"] ==
               model_url

      assert response["resource"]["source_url"] ==
               "https://manyfold.example/models/pocket-robot"
    end

    test "does not expose a private native resource stored as a remote actor", %{conn: conn} do
      model_url = "https://manyfold.example/federation/actors/private-model"

      insert(:user,
        actor_extensions: %{
          "f3di:concreteType" => "3DModel",
          "to" => ["https://manyfold.example/followers"]
        },
        actor_type: "Service",
        ap_id: model_url,
        local: false,
        name: "Private model",
        nickname: "private-model@manyfold.example"
      )

      response =
        conn
        |> get("/api/v1/discovery/native-objects/resolve", %{"q" => model_url})
        |> json_response(200)

      assert response == %{"result_type" => "not_found"}
    end
  end

  describe "POST /api/v1/discovery/native-objects" do
    setup do: oauth_access(["write:statuses"])

    test "streams authored native objects to token-backed user sockets", %{
      conn: conn,
      user: user
    } do
      stream_token = insert(:oauth_token, user: user, scopes: ["read"])

      assert {:ok, _topic} =
               Pleroma.Web.Streamer.get_topic_and_add_socket("user", user, stream_token)

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A spare drill is available for a local loan.",
          "fields" => %{
            "flow_action" => "use",
            "purpose" => "offer",
            "resource" => "Spare drill"
          },
          "template" => "coordination",
          "title" => "Share a spare drill",
          "visibility" => "public"
        })
        |> json_response(200)

      response_id = response["id"]

      assert_receive {
                       :render_with_user,
                       Pleroma.Web.StreamerView,
                       "update.json",
                       %{id: ^response_id} = streamed_activity,
                       _topic
                     },
                     2_000

      assert streamed_activity.id == response["id"]
      assert streamed_activity.object.data["id"] == response["uri"]
    end

    test "streams the exact status id when an authored native object is deleted", %{
      conn: conn,
      user: user
    } do
      stream_token = insert(:oauth_token, user: user, scopes: ["read"])

      assert {:ok, _topic} =
               Pleroma.Web.Streamer.get_topic_and_add_socket("user", user, stream_token)

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "Remove this project after the streaming check.",
          "fields" => %{"project_status" => "active"},
          "reference_url" => "https://forge.example/projects/temporary-streamed-project",
          "template" => "software",
          "title" => "Temporary streamed project",
          "visibility" => "public"
        })
        |> json_response(200)

      streamed_source = Pleroma.Activity.get_by_id_with_object(response["id"])

      assert streamed_source.actor == user.ap_id
      assert "user" in Pleroma.Activity.Ir.Topics.get_activity_topics(streamed_source)

      assert user.id in Enum.map(
               Pleroma.User.get_recipients_from_activity(streamed_source),
               & &1.id
             )

      assert_receive {
                       :render_with_user,
                       Pleroma.Web.StreamerView,
                       "update.json",
                       _streamed_activity,
                       _topic
                     },
                     2_000

      conn
      |> delete("/api/v1/statuses/#{response["id"]}")
      |> response(200)

      assert_receive {:text, encoded_event}

      assert %{"event" => "delete", "payload" => status_id} = Jason.decode!(encoded_event)
      assert status_id == response["id"]
    end

    test "publishes photo stories as interoperable Notes with image attachments", %{
      conn: conn,
      user: user
    } do
      attachment = insert(:attachment, user: user)

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A captioned photograph for the federated photo timeline.",
          "media_ids" => [to_string(attachment.id)],
          "template" => "photo",
          "title" => "Harbour at dusk",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Note"
      assert object.data["https://unfathomably.social/ns#family"] == "photo"
      assert object.data["https://unfathomably.social/ns#kind"] == "photo_story"
      assert [_attachment | _rest] = object.data["attachment"]
      refute Map.has_key?(object.data, "url")
    end

    test "publishes Smithereen albums with explicit public privacy", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A federated photo album.",
          "fields" => %{"smithereen_kind" => "album"},
          "template" => "smithereen_album",
          "title" => "Smithereen album",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])
      public_privacy = %{"allowedTo" => [Pleroma.Constants.as_public()]}

      assert object.data["type"] == "PhotoAlbum"
      assert object.data["viewPrivacy"] == public_privacy
      assert object.data["commentPrivacy"] == public_privacy
      assert object.data["displayOrder"] == 0
    end

    test "creates a Smithereen board topic request for a cached remote group", %{conn: conn} do
      group =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://smithereen.example/groups/1",
          inbox: "https://smithereen.example/groups/1/inbox"
        )

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The opening board-topic message.",
          "fields" => %{"target_group" => group.ap_id},
          "template" => "smithereen_topic",
          "title" => "A federated board topic",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Note"
      assert object.data["https://unfathomably.social/ns#family"] == "groups"
      assert object.data["https://unfathomably.social/ns#kind"] == "smithereen_board_topic"

      request =
        Pleroma.Repo.all(Pleroma.Activity)
        |> Enum.find(&(&1.data["type"] == "TopicCreationRequest"))

      assert request.data["to"] == [group.ap_id]
      assert request.data["object"]["type"] == "Note"
      assert request.data["object"]["id"] == object.data["id"]
      assert request.data["object"]["to"] == [group.ap_id]

      assert {:ok, prepared} =
               Pleroma.Web.ActivityPub.Transmogrifier.prepare_outgoing(request.data)

      assert prepared["@context"] == [
               "https://www.w3.org/ns/activitystreams",
               "https://w3id.org/security/v1",
               %{
                 "sm" => "http://smithereen.software/ns#",
                 "TopicCreationRequest" => "sm:TopicCreationRequest"
               }
             ]
    end

    test "publishes coordination records for ValueFlows and Mutual Aid consumers", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A cordless drill is available for a short local loan.",
          "fields" => %{
            "flow_action" => "use",
            "purpose" => "offer",
            "resource" => "Cordless drill"
          },
          "template" => "coordination",
          "title" => "Borrow a cordless drill",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == ["ValueFlows:Proposal", "maid:Offer"]
      assert object.data["pair:label"] == "Borrow a cordless drill"
      assert object.data["summary"] == ""
      assert response["sensitive"] == false
      assert response["spoiler_text"] == ""
      assert get_in(response, ["pleroma", "native", "type"]) == "ValueFlows:Proposal"
      assert get_in(response, ["pleroma", "native", "fields", "family"]) == "coordination"

      assert [proposed_intent] = object.data["publishes"]
      assert proposed_intent["id"] == response["uri"] <> "#proposed-intent"
      assert proposed_intent["type"] == "ValueFlows:ProposedIntent"
      assert proposed_intent["attributedTo"] == object.data["attributedTo"]
      assert proposed_intent["reciprocal"] == false

      assert intent = proposed_intent["publishes"]
      assert intent["id"] == response["uri"] <> "#intent"
      assert intent["type"] == "ValueFlows:Intent"
      assert intent["name"] == "Cordless drill"
      assert intent["action"] == "use"
      assert intent["provider"] == object.data["attributedTo"]

      assert Enum.any?(object.data["@context"], fn
               %{"maid" => "https://mutual-aid.app/ns/core#"} -> true
               _context -> false
             end)
    end

    test "turns a participant response into a direct ValueFlows commitment", %{
      conn: conn,
      token: token,
      user: organizer
    } do
      proposal =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "Help is needed to repair a community bicycle.",
          "fields" => %{
            "flow_action" => "work",
            "purpose" => "request",
            "resource" => "Bicycle repair"
          },
          "template" => "coordination",
          "title" => "Repair a community bicycle",
          "visibility" => "public"
        })
        |> json_response(200)

      responder = insert(:user)
      responder_token = insert(:oauth_token, user: responder, scopes: ["write:statuses"])

      response =
        conn
        |> recycle()
        |> assign(:user, responder)
        |> assign(:token, responder_token)
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "I can bring tools and help on Saturday.",
          "fields" => %{"response_kind" => "commitment"},
          "reference_url" => proposal["uri"],
          "template" => "coordination",
          "title" => "Help offered for Repair a community bicycle",
          "visibility" => "private"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == ["ValueFlows:Commitment", "ValueFlows:Intent", "Note"]
      assert object.data["state"] == "committed"
      assert object.data["action"] == "work"
      assert object.data["resource"] == "Bicycle repair"
      assert object.data["provider"] == responder.ap_id
      assert object.data["receiver"] == organizer.ap_id
      assert object.data["inReplyTo"] == proposal["uri"]
      assert object.data["target"] == proposal["uri"]
      assert object.data["satisfies"] == [proposal["uri"] <> "#intent"]
      assert object.data["to"] == [organizer.ap_id]
      assert object.data["cc"] == []
      assert object.data["indexable"] == false
      assert object.data["discoverable"] == false
      assert object.data["summary"] == ""
      assert Pleroma.Web.ActivityPub.Visibility.get_visibility(object) == "direct"
      refute Pleroma.Constants.as_public() in object.data["to"]

      assert token.user_id == organizer.id
    end

    test "reduces shared marketplace coordinates to an approximate area", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A local listing in the southern and western hemispheres.",
          "fields" => %{
            "currency" => "CAD",
            "latitude" => "-33.8688",
            "listing_type" => "offer",
            "longitude" => "-70.6693",
            "price" => "25.00",
            "share_with_marketplaces" => true
          },
          "template" => "markets",
          "title" => "Signed-coordinate listing",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["latitude"] == "-33.87"
      assert object.data["longitude"] == "-70.67"
    end

    test "discards coordinates when marketplace sharing is off", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A listing intended only for the local social audience.",
          "fields" => %{
            "latitude" => "43.6532",
            "listing_type" => "offer",
            "longitude" => "-79.3832"
          },
          "template" => "markets",
          "title" => "Local-only listing",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      refute Map.has_key?(object.data, "latitude")
      refute Map.has_key?(object.data, "longitude")
    end

    test "normalizes a shared giveaway and publishes searchable listing tags", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A working radio that needs a new home.",
          "fields" => %{
            "currency" => "cad",
            "latitude" => "43.6532",
            "listing_mode" => "giveaway",
            "longitude" => "-79.3832",
            "share_with_marketplaces" => true,
            "tags" => "radio, free stuff"
          },
          "template" => "markets",
          "title" => "Free shortwave radio",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["listingMode"] == "giveaway"
      assert object.data["listingType"] == "offer"
      assert object.data["marketplaceDelivery"] == true
      assert object.data["price"] == "0.00"
      assert object.data["priceCurrency"] == "CAD"
      assert object.data["latitude"] == "43.65"
      assert object.data["longitude"] == "-79.38"

      assert object.data["tag"]
             |> Enum.map(& &1["name"])
             |> Enum.sort() == ["#free_stuff", "#radio"]
    end

    test "rejects marketplace delivery without an approximate public area", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A listing that is not ready for connected marketplaces.",
          "fields" => %{
            "currency" => "CAD",
            "listing_mode" => "sell",
            "price" => "25.00",
            "share_with_marketplaces" => true
          },
          "template" => "markets",
          "title" => "Incomplete marketplace listing",
          "visibility" => "public"
        })
        |> json_response(422)

      assert response["error"] ==
               "An approximate location is required for connected marketplaces"
    end

    test "rejects marketplace coordinates outside geographic bounds", %{conn: conn} do
      base_params = %{
        "content" => "A listing with invalid public coordinates.",
        "fields" => %{
          "currency" => "CAD",
          "latitude" => "43.6532",
          "listing_type" => "offer",
          "longitude" => "-79.3832",
          "price" => "25.00"
        },
        "template" => "markets",
        "title" => "Out-of-range listing",
        "visibility" => "public"
      }

      for {field, value, error} <- [
            {"latitude", "90.000001", "Latitude must be between -90 and 90"},
            {"longitude", "-180.000001", "Longitude must be between -180 and 180"}
          ] do
        params = put_in(base_params, ["fields", field], value)

        response =
          conn
          |> post("/api/v1/discovery/native-objects", params)
          |> json_response(422)

        assert response["error"] == error
      end
    end

    test "publishes Wanderer-style route tags and derived metrics", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A shaded riverside walk with one steep bank.",
          "fields" => %{
            "difficulty" => "easy",
            "distance" => "1240",
            "distance_unit" => "m",
            "duration" => "900",
            "elevation_gain" => "18",
            "elevation_loss" => "16",
            "latitude" => "45.4215",
            "location" => "Ottawa River trailhead",
            "longitude" => "-75.6972",
            "route_kind" => "walk",
            "tags" => "river, dog friendly"
          },
          "reference_url" => "https://trails.example/routes/river-walk.gpx",
          "template" => "routes",
          "title" => "River walk",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["gpxUrl"] == "https://trails.example/routes/river-walk.gpx"
      assert object.data["routeKind"] == "walk"

      assert object.data["location"] == %{
               "latitude" => "45.4215",
               "longitude" => "-75.6972",
               "name" => "Ottawa River trailhead",
               "type" => "Place"
             }

      tag_names =
        object.data["tag"]
        |> Enum.filter(&is_map/1)
        |> Enum.map(& &1["name"])

      assert "#river" in tag_names
      assert "#dog_friendly" in tag_names

      assert Enum.any?(
               object.data["tag"],
               &(&1["name"] == "distance" and &1["content"] == "1240m")
             )
    end

    test "publishes Manyfold-style human metadata without manual file protocol fields", %{
      conn: conn
    } do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A printable enclosure with assembly and attribution notes.",
          "fields" => %{
            "collection" => "Radio enclosures",
            "creator" => "Example Designer",
            "license" => "CC-BY-SA-4.0",
            "tags" => "radio, enclosure"
          },
          "reference_url" => "https://models.example/objects/radio-enclosure.stl",
          "template" => "models",
          "title" => "Shortwave radio enclosure",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["f3di:concreteType"] == "3DModel"
      assert is_binary(object.data["modelActor"])
      assert object.data["creator"] == "Example Designer"
      assert object.data["collection"] == "Radio enclosures"
      assert object.data["fileFormat"] == "STL"
      assert object.data["spdx:license"] == %{"spdx:licenseId" => "CC-BY-SA-4.0"}
      assert object.data["indexable"] == true
      assert object.data["discoverable"] == true

      model_actor = Pleroma.User.get_cached_by_ap_id(object.data["modelActor"])

      assert %Pleroma.User{
               actor_type: "Service",
               actor_types: ["Service"],
               invisible: true,
               local: true
             } = model_actor

      assert model_actor.actor_extensions["f3di:concreteType"] == "3DModel"
      assert model_actor.actor_extensions["attributedTo"]["@id"] == conn.assigns.user.ap_id
      assert model_actor.actor_extensions["spdx:license"] == %{"spdx:licenseId" => "CC-BY-SA-4.0"}

      assert Enum.any?(
               model_actor.actor_extensions["attachment"],
               &(&1["href"] == "https://models.example/objects/radio-enclosure.stl")
             )

      assert response["pleroma"]["native"]["fields"]["model_actor"] == model_actor.ap_id

      assert object.data["tag"]
             |> Enum.filter(&is_map/1)
             |> Enum.map(& &1["name"])
             |> Enum.sort() == ["#enclosure", "#radio"]
    end

    test "uses the model file rather than its cover image as the resource", %{
      conn: conn,
      user: user
    } do
      image_url = "https://media.example/model-cover.png"
      model_url = "https://media.example/enclosure.stl"

      image =
        insert(:attachment,
          user: user,
          data: %{
            "actor" => user.ap_id,
            "id" => image_url,
            "mediaType" => "image/png",
            "type" => "Document",
            "url" => [%{"href" => image_url, "mediaType" => "image/png", "type" => "Link"}]
          }
        )

      model =
        insert(:attachment,
          user: user,
          data: %{
            "actor" => user.ap_id,
            "id" => model_url,
            "mediaType" => "model/stl",
            "type" => "Document",
            "url" => [%{"href" => model_url, "mediaType" => "model/stl", "type" => "Link"}]
          }
        )

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A printable enclosure with cover art.",
          "media_ids" => [to_string(image.id), to_string(model.id)],
          "template" => "models",
          "title" => "Enclosure with cover",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])
      actor = Pleroma.User.get_cached_by_ap_id(object.data["modelActor"])

      assert object.data["resourceUrl"] == model_url
      assert object.data["fileFormat"] == "STL"
      assert actor.actor_extensions["resourceUrl"] == model_url
    end

    test "rejects a cover image without a model file or reference", %{conn: conn, user: user} do
      image_url = "https://media.example/image-only.png"

      image =
        insert(:attachment,
          user: user,
          data: %{
            "actor" => user.ap_id,
            "id" => image_url,
            "mediaType" => "image/png",
            "type" => "Document",
            "url" => [%{"href" => image_url, "mediaType" => "image/png", "type" => "Link"}]
          }
        )

      conn
      |> post("/api/v1/discovery/native-objects", %{
        "content" => "Cover art is not a model file.",
        "media_ids" => [to_string(image.id)],
        "template" => "models",
        "title" => "Image only",
        "visibility" => "public"
      })
      |> json_response(422)
    end

    test "does not advertise unlisted Manyfold models for catalogue discovery", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A model shared by direct link rather than catalogue search.",
          "fields" => %{"file_format" => "STL", "printable" => true},
          "reference_url" => "https://models.example/objects/private-stand.stl",
          "template" => "models",
          "title" => "Unlisted tablet stand",
          "visibility" => "unlisted"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["indexable"] == false
      assert object.data["discoverable"] == false
    end

    test "removes retained followers locally before deleting a native model actor", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A temporary printable enclosure.",
          "reference_url" => "https://models.example/objects/temporary-enclosure.stl",
          "template" => "models",
          "title" => "Temporary enclosure",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])
      model_actor = Pleroma.User.get_cached_by_ap_id(object.data["modelActor"])

      follower =
        insert(:user,
          ap_id: "https://manyfold.example/federation/actors/maker",
          inbox: "https://manyfold.example/federation/actors/maker/inbox",
          local: false,
          nickname: "maker@manyfold.example"
        )

      follow_id = Pleroma.Web.ActivityPub.Utils.generate_activity_id()

      follow =
        insert(:follow_activity,
          actor: follower.ap_id,
          data: %{
            "actor" => follower.ap_id,
            "id" => follow_id,
            "object" => model_actor.ap_id,
            "state" => "accept",
            "to" => [model_actor.ap_id],
            "type" => "Follow"
          }
        )

      assert {:ok, _follower, _model_actor} =
               Pleroma.User.follow(follower, model_actor, :follow_accept)

      assert :ok = Pleroma.Web.ActivityPub.NativeModelActor.maybe_delete(object)
      refute Pleroma.User.following?(follower, model_actor)
      assert Pleroma.Repo.reload(follow).data["state"] == "accept"

      assert %Pleroma.Activity{data: delete_data} =
               Pleroma.Repo.one!(
                 from(activity in Pleroma.Activity,
                   where: activity.actor == ^model_actor.ap_id,
                   where: fragment("?->>'type'", activity.data) == "Delete"
                 )
               )

      assert follower.ap_id in delete_data["to"]

      refute Pleroma.Repo.exists?(
               from(activity in Pleroma.Activity,
                 where: activity.actor == ^model_actor.ap_id,
                 where: fragment("?->>'type'", activity.data) == "Reject"
               )
             )
    end

    test "rejects a book ISBN with an invalid length", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A review with a mistyped ISBN.",
          "fields" => %{"isbn" => "123456789012"},
          "reference_url" => "https://books.example/book/alien-federation",
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(422)

      assert response["error"] =~ "valid ISBN-10 or ISBN-13"
    end

    test "normalizes a valid hyphenated book ISBN", %{conn: conn} do
      clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A review of this edition.",
          "fields" => %{"isbn" => "978-0-14-032872-1"},
          "reference_url" => "https://books.example/book/alien-federation",
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(200)

      assert Pleroma.Object.get_by_ap_id(response["uri"]).data["isbn"] == "9780140328721"
    end

    test "publishes BookWyrm-compatible review references", %{conn: conn} do
      book = "https://books.example/book/alien-federation"
      clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A careful review.",
          "fields" => %{"author" => "A. Reader", "rating" => "4.5"},
          "reference_url" => book,
          "spoiler_text" => "Discusses the ending",
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Review"
      assert object.data["inReplyToBook"] == book
      assert object.data["rating"] == 4.5
      assert object.data["ratingBest"] == 5
      assert object.data["sensitive"] == true
      assert object.data["summary"] == "Discusses the ending"
      refute Map.has_key?(object.data, "readingStatus")
      refute Map.has_key?(object.data, "book")
    end

    test "publishes BookWyrm-compatible comments", %{conn: conn} do
      book = "https://books.example/book/alien-federation"
      clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The middle chapter changes the argument.",
          "fields" => %{"book_action" => "comment", "page" => 142},
          "reference_url" => book,
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Comment"
      assert object.data["inReplyToBook"] == book
      assert object.data["page"] == 142
      refute Map.has_key?(object.data, "rating")
    end

    test "publishes BookWyrm-compatible quotations", %{conn: conn} do
      book = "https://books.example/book/alien-federation"
      clear_config([:native_discovery, :bookwyrm_indexes], ["https://books.example"])

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "This captures the central problem.",
          "fields" => %{
            "book_action" => "quote",
            "page" => 73,
            "quote" => "Compatibility is a workflow, not a vocabulary."
          },
          "reference_url" => book,
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Quotation"
      assert object.data["inReplyToBook"] == book
      assert object.data["page"] == 73
      assert object.data["quote"] == "Compatibility is a workflow, not a vocabulary."
      refute Map.has_key?(object.data, "rating")
    end

    test "keeps shelf state out of Review objects", %{conn: conn} do
      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "Starting this today.",
          "fields" => %{"reading_status" => "reading"},
          "reference_url" => "https://books.example/book/alien-federation",
          "template" => "books",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(422)

      assert response["error"] =~ "Reading status is not supported"
    end

    test "publishes NeoDB-compatible cultural relationships", %{conn: conn} do
      item = "https://culture.example/movie/alien-federation"
      clear_config([:native_discovery, :neodb_indexes], ["https://culture.example"])

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A careful review of the adaptation.",
          "fields" => %{"category" => "film", "rating" => 8, "status" => "complete"},
          "reference_url" => item,
          "template" => "culture",
          "title" => "Alien Federation",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])
      relationships = object.data["relatedWith"]

      assert object.data["type"] == "Article"

      assert %{
               "type" => "Review",
               "name" => "Alien Federation",
               "withRegardTo" => ^item
             } = Enum.find(relationships, &(&1["type"] == "Review"))

      assert %{
               "type" => "Status",
               "status" => "complete",
               "withRegardTo" => ^item
             } = Enum.find(relationships, &(&1["type"] == "Status"))

      assert %{
               "type" => "Rating",
               "value" => 8,
               "best" => 10,
               "worst" => 1,
               "withRegardTo" => ^item
             } = Enum.find(relationships, &(&1["type"] == "Rating"))

      assert Enum.any?(
               object.data["tag"],
               &(&1["type"] == "Movie" and &1["href"] == item and
                   &1["name"] == "Alien Federation")
             )
    end

    test "publishes Wanderer-shaped trail notes", %{conn: conn} do
      gpx = "https://routes.example/alien-escarpment.gpx"

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A steep escarpment trail.",
          "fields" => %{
            "difficulty" => "hard",
            "distance" => "12.5",
            "distance_unit" => "km",
            "route_kind" => "hike"
          },
          "reference_url" => gpx,
          "template" => "routes",
          "title" => "Alien Escarpment",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Note"
      assert object.data["gpxUrl"] == gpx
      assert response["uri"] =~ "/api/v1/trail/"

      assert Enum.any?(object.data["attachment"], fn attachment ->
               attachment["type"] == "Document" and
                 attachment["mediaType"] == "application/xml+gpx" and
                 Enum.any?(List.wrap(attachment["url"]), &(&1["href"] == gpx))
             end)

      activitypub_response =
        conn
        |> recycle()
        |> put_req_header("accept", "application/activity+json")
        |> get(URI.parse(response["uri"]).path)
        |> json_response(200)

      assert activitypub_response["id"] == response["uri"]

      assert Enum.any?(
               object.data["tag"],
               &(&1["name"] == "distance" and &1["content"] == "12500.0m")
             )

      assert Enum.any?(
               object.data["tag"],
               &(&1["name"] == "category" and &1["content"] == "hike")
             )
    end

    test "publishes an honest Manyfold compatibility note", %{conn: conn} do
      model = "https://models.example/files/tablet-stand.stl"

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A printable tablet stand.",
          "fields" => %{"file_format" => "STL", "printable" => true},
          "reference_url" => model,
          "template" => "models",
          "title" => "Tablet stand",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Note"
      assert object.data["f3di:compatibilityNote"] == true
      assert object.data["resourceUrl"] == model
    end

    test "gives ForgeFed tickets repository context and a streamable delete", %{
      conn: conn,
      user: user
    } do
      repository = "https://forge.example/projects/unfathomably"

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The ticket needs a repository context.",
          "fields" => %{"repository" => repository, "ticket_kind" => "bug"},
          "template" => "software",
          "title" => "Missing context",
          "visibility" => "public"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(response["uri"])

      assert object.data["type"] == "Ticket"
      assert object.data["context"] == repository
      assert object.data["repository"] == repository

      assert {:ok, %Pleroma.Activity{data: %{"deleted_activity_id" => deleted_activity_id}}} =
               Pleroma.Web.CommonAPI.delete(response["id"], user)

      assert deleted_activity_id == response["id"]
    end

    test "offers a Ticket to a known remote ForgeFed tracker", %{conn: conn, user: user} do
      tracker_url = "https://vervis.example/decks/native-issues"

      insert(:user,
        actor_type: "TicketTracker",
        ap_id: tracker_url,
        inbox: tracker_url <> "/inbox",
        local: false,
        name: "Native issues",
        nickname: "native-issues@vervis.example"
      )

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "This issue should become native tracker state.",
          "fields" => %{"repository" => tracker_url, "ticket_kind" => "bug"},
          "template" => "software",
          "title" => "Native tracker issue",
          "visibility" => "public"
        })
        |> json_response(200)

      local_ticket = Pleroma.Object.get_by_ap_id(response["uri"])
      assert local_ticket.data["type"] == "Ticket"
      assert local_ticket.data["context"] == tracker_url

      offer =
        Pleroma.Repo.one(
          from(activity in Pleroma.Activity,
            where: fragment("?->>'type' = 'Offer'", activity.data),
            where: fragment("?->>'actor' = ?", activity.data, ^user.ap_id),
            order_by: [desc: activity.id],
            limit: 1
          )
        )

      assert offer.data["target"] == tracker_url
      assert offer.data["to"] == [tracker_url]
      assert offer.data["context"] == local_ticket.data["id"]
      assert offer.data["object"]["type"] == "Ticket"
      assert offer.data["object"]["attributedTo"] == user.ap_id
      assert offer.data["object"]["context"] == tracker_url
      assert offer.data["object"]["summary"] == "Native tracker issue"

      assert offer.data["object"]["source"] == %{
               "content" => "This issue should become native tracker state.",
               "mediaType" => "text/markdown; variant=Pandoc"
             }

      refute Map.has_key?(offer.data["object"], "id")
    end

    test "publishes a video through a managed local channel with PeerTube attribution", %{
      conn: conn,
      user: user
    } do
      stream_token = insert(:oauth_token, user: user, scopes: ["read"])

      assert {:ok, _topic} =
               Pleroma.Web.Streamer.get_topic_and_add_socket("user", user, stream_token)

      {:ok, channel} =
        Pleroma.Web.FederatedTarget.create_local_group(user, %{
          "display_name" => "Workshop videos",
          "posting_restricted_to_mods" => true
        })

      video_url = "https://media.example/workbench.mp4"

      attachment =
        insert(:attachment,
          user: user,
          data: %{
            "actor" => user.ap_id,
            "duration" => "PT4S",
            "id" => video_url,
            "mediaType" => "video/mp4",
            "size" => 2_048,
            "type" => "Document",
            "url" => [
              %{
                "height" => 360,
                "href" => video_url,
                "mediaType" => "video/mp4",
                "type" => "Link",
                "width" => 640
              }
            ]
          }
        )

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "channel_group_id" => channel.id,
          "content" => "A browser-authored workshop video.",
          "fields" => %{"category" => "Education"},
          "media_ids" => [to_string(attachment.id)],
          "template" => "video",
          "title" => "Build a durable workbench",
          "visibility" => "public"
        })
        |> json_response(200)

      response_id = response["id"]

      assert_receive {
                       :render_with_user,
                       Pleroma.Web.StreamerView,
                       "update.json",
                       %{id: ^response_id} = streamed_activity,
                       _topic
                     },
                     2_000

      assert streamed_activity.id == response["id"]

      object = Pleroma.Object.get_by_ap_id(response["uri"])
      prepared = Pleroma.Web.ActivityPub.Transmogrifier.prepare_object(object.data)

      assert object.data["channel"] == "Workshop videos"

      assert Pleroma.Web.ActivityPub.Addressing.addressed_group_ap_ids(object.data) == [
               channel.ap_id
             ]

      assert prepared["attributedTo"] == [
               %{"id" => channel.ap_id, "type" => "Group"},
               %{"id" => user.ap_id, "type" => user.actor_type}
             ]

      assert prepared["audience"] == channel.ap_id
      assert prepared["duration"] == "PT4S"
      assert prepared["mediaType"] == "text/html"
      assert prepared["updated"] == prepared["published"]
      assert prepared["views"] == 0
      assert {:ok, _uuid} = Ecto.UUID.cast(prepared["uuid"])

      assert prepared["url"] == [
               %{
                 "height" => 360,
                 "href" => video_url,
                 "mediaType" => "video/mp4",
                 "size" => 2_048,
                 "type" => "Link"
               }
             ]

      assert prepared["icon"] == %{
               "height" => 0,
               "mediaType" => "image/png",
               "type" => "Image",
               "url" => Pleroma.Web.Endpoint.url() <> "/favicon.png",
               "width" => 0
             }

      refute Map.has_key?(prepared, "category")
      assert prepared["https://unfathomably.social/ns#detail"] == "Education"

      refute Map.has_key?(prepared, "pleroma_internal")
    end

    test "rejects publishing a video through somebody else's channel", %{
      conn: conn,
      user: user
    } do
      owner = insert(:user)

      {:ok, channel} =
        Pleroma.Web.FederatedTarget.create_local_group(owner, %{
          "display_name" => "Owner-only videos",
          "posting_restricted_to_mods" => true
        })

      attachment = insert(:attachment, user: user)

      response =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "channel_group_id" => channel.id,
          "content" => "This must not acquire somebody else's channel attribution.",
          "media_ids" => [to_string(attachment.id)],
          "template" => "video",
          "title" => "Unauthorized channel video",
          "visibility" => "public"
        })
        |> json_response(422)

      assert response["error"] ==
               "Only a channel owner or moderator can publish videos to that channel"
    end
  end

  describe "PUT /api/v1/discovery/native-objects/:id" do
    setup do: oauth_access(["write:statuses"])

    test "edits an owned route without changing its identity, audience, or resource", %{
      conn: conn
    } do
      gpx = "https://trails.example/routes/editable-river-walk.gpx"

      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The original route notes.",
          "fields" => %{
            "difficulty" => "easy",
            "distance" => "1200",
            "distance_unit" => "m",
            "latitude" => "45.4215",
            "location" => "South trailhead",
            "longitude" => "-75.6972",
            "route_kind" => "walk"
          },
          "reference_url" => gpx,
          "template" => "routes",
          "title" => "Editable river walk",
          "visibility" => "public"
        })
        |> json_response(200)

      original = Pleroma.Object.get_by_ap_id(created["uri"])

      assert original.data["source"] == %{
               "content" => "The original route notes.",
               "mediaType" => "text/plain"
             }

      edited =
        conn
        |> put("/api/v1/discovery/native-objects/#{created["id"]}", %{
          "content" => "The revised route notes with a safer trailhead.",
          "fields" => %{
            "difficulty" => "moderate",
            "distance" => "1300",
            "distance_unit" => "m",
            "latitude" => "45.4300",
            "location" => "North trailhead",
            "longitude" => "-75.6900",
            "route_kind" => "hike"
          },
          "reference_url" => gpx,
          "template" => "routes",
          "title" => "Editable river walk revised",
          "visibility" => "public"
        })
        |> json_response(200)

      updated = Pleroma.Object.get_by_ap_id(created["uri"])

      assert edited["id"] == created["id"]
      assert edited["uri"] == created["uri"]
      assert updated.data["id"] == original.data["id"]
      assert updated.data["published"] == original.data["published"]
      assert updated.data["to"] == original.data["to"]
      assert updated.data["cc"] == original.data["cc"]
      assert updated.data["name"] == "Editable river walk revised"
      assert updated.data["content"] =~ "revised route notes"
      assert updated.data["gpxUrl"] == gpx
      assert updated.data["routeKind"] == "hike"
      assert updated.data["difficulty"] == "moderate"

      assert updated.data["location"] == %{
               "latitude" => "45.4300",
               "longitude" => "-75.6900",
               "name" => "North trailhead",
               "type" => "Place"
             }

      assert is_binary(updated.data["updated"])

      rendered = ObjectView.render("object.json", %{object: updated})

      assert rendered["location"] == %{
               "latitude" => 45.43,
               "longitude" => -75.69,
               "name" => "North trailhead",
               "type" => "Place"
             }

      partial_location = Map.take(updated.data["location"], ["name", "type"])

      partial_cached_object = %{
        updated
        | data: Map.put(updated.data, "location", partial_location)
      }

      partial_rendered = ObjectView.render("object.json", %{object: partial_cached_object})

      assert partial_rendered["location"] == rendered["location"]

      assert Enum.count(
               rendered["tag"],
               &(&1["name"] == "distance" and &1["type"] == "Note")
             ) == 1

      assert Enum.any?(
               updated.data["tag"],
               &(&1["name"] == "distance" and &1["content"] == "1300m")
             )
    end

    test "edits an owned long-form Article without changing its identity or audience", %{
      conn: conn
    } do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The original article body.",
          "fields" => %{
            "byline" => "Alice",
            "language" => "en",
            "subtitle" => "The original deck",
            "tags" => "federation, essays"
          },
          "template" => "longform",
          "title" => "An editable article",
          "visibility" => "public"
        })
        |> json_response(200)

      original = Pleroma.Object.get_by_ap_id(created["uri"])

      edited =
        conn
        |> put("/api/v1/discovery/native-objects/#{created["id"]}", %{
          "content" => "The revised article body, saved through the article editor.",
          "fields" => %{
            "byline" => "Alice Example",
            "language" => "en-CA",
            "subtitle" => "A more useful deck",
            "tags" => "federation, essays, editing"
          },
          "template" => "longform",
          "title" => "An editable article, revised",
          "visibility" => "public"
        })
        |> json_response(200)

      updated = Pleroma.Object.get_by_ap_id(created["uri"])

      assert edited["id"] == created["id"]
      assert edited["uri"] == created["uri"]

      assert edited["pleroma"]["native"]["fields"]["title"] ==
               "An editable article, revised"

      assert updated.data["id"] == original.data["id"]
      assert updated.data["published"] == original.data["published"]
      assert updated.data["to"] == original.data["to"]
      assert updated.data["cc"] == original.data["cc"]
      assert updated.data["name"] == "An editable article, revised"
      assert updated.data["content"] =~ "revised article body"
      assert updated.data["subtitle"] == "A more useful deck"
      assert updated.data["author"] == "Alice Example"
      assert updated.data["language"] == "en-CA"

      assert updated.data["source"] == %{
               "content" => "The revised article body, saved through the article editor.",
               "mediaType" => "text/plain"
             }

      source =
        conn
        |> recycle()
        |> get("/api/v1/statuses/#{created["id"]}/source")
        |> json_response(200)

      assert source["text"] == "The revised article body, saved through the article editor."
      assert source["content_type"] == "text/plain"
      assert is_binary(updated.data["updated"])
    end

    test "asks the controlling Smithereen group to rename its authoritative BoardTopic", %{
      conn: conn,
      user: user
    } do
      group =
        insert(:user,
          local: false,
          actor_type: "Group",
          ap_id: "https://smithereen.example/groups/rename",
          inbox: "https://smithereen.example/groups/rename/inbox"
        )

      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "The original board-topic opening message.",
          "fields" => %{"target_group" => group.ap_id},
          "template" => "smithereen_topic",
          "title" => "Original board topic",
          "visibility" => "public"
        })
        |> json_response(200)

      opener = Pleroma.Object.get_by_ap_id(created["uri"])
      topic_id = "https://smithereen.example/topics/authoritative"
      now = Pleroma.Web.ActivityPub.Utils.make_date()

      assert {:ok, topic} =
               Pleroma.Object.create(%{
                 "attributedTo" => group.ap_id,
                 "author" => user.ap_id,
                 "firstComment" => opener.data["id"],
                 "id" => topic_id,
                 "name" => "Original board topic",
                 "published" => now,
                 "type" => "BoardTopic",
                 "updated" => now
               })

      assert {:ok, ^topic, []} =
               Pleroma.Web.ActivityPub.SpecializedSideEffects.handle(topic, [])

      edited =
        conn
        |> put("/api/v1/discovery/native-objects/#{created["id"]}", %{
          "content" => "The renamed board-topic opening message.",
          "fields" => %{"target_group" => group.ap_id},
          "template" => "smithereen_topic",
          "title" => "Renamed board topic",
          "visibility" => "public"
        })
        |> json_response(200)

      assert edited["id"] == created["id"]

      rename_request =
        Pleroma.Repo.all(Pleroma.Activity)
        |> Enum.find(&(&1.data["type"] == "TopicRenameRequest"))

      assert rename_request.data["actor"] == user.ap_id
      assert rename_request.data["name"] == "Renamed board topic"
      assert rename_request.data["to"] == [group.ap_id]
      assert rename_request.data["object"]["id"] == topic_id
      assert rename_request.data["object"]["type"] == "BoardTopic"
      assert rename_request.data["object"]["attributedTo"] == group.ap_id
      assert rename_request.data["object"]["firstComment"] == opener.data["id"]
      refute Map.has_key?(rename_request.data["object"], "_unfathomably_native")

      assert {:ok, prepared} =
               Pleroma.Web.ActivityPub.Transmogrifier.prepare_outgoing(rename_request.data)

      assert prepared["@context"] == [
               "https://www.w3.org/ns/activitystreams",
               "https://w3id.org/security/v1",
               %{
                 "BoardTopic" => "sm:BoardTopic",
                 "author" => %{"@id" => "sm:author", "@type" => "@id"},
                 "firstComment" => %{"@id" => "sm:firstComment", "@type" => "@id"},
                 "isLocked" => "sm:isLocked",
                 "pinnedAt" => "sm:pinnedAt",
                 "sm" => "http://smithereen.software/ns#",
                 "TopicRenameRequest" => "sm:TopicRenameRequest"
               }
             ]
    end

    test "does not let another account edit the route", %{conn: conn} do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "An owner-only route.",
          "fields" => %{"route_kind" => "trail"},
          "reference_url" => "https://trails.example/routes/owner-only.gpx",
          "template" => "routes",
          "title" => "Owner-only route",
          "visibility" => "public"
        })
        |> json_response(200)

      intruder = insert(:user)
      token = insert(:oauth_token, user: intruder, scopes: ["write:statuses"])

      response =
        conn
        |> assign(:user, intruder)
        |> assign(:token, token)
        |> put("/api/v1/discovery/native-objects/#{created["id"]}", %{
          "content" => "An unauthorized edit.",
          "fields" => %{"route_kind" => "trail"},
          "reference_url" => "https://trails.example/routes/owner-only.gpx",
          "template" => "routes",
          "title" => "Hijacked route",
          "visibility" => "public"
        })
        |> json_response(403)

      assert response["error"] == "You cannot edit this native object"
    end
  end

  describe "PATCH /api/v1/discovery/native-objects/:id/state" do
    setup do: oauth_access(["write:statuses"])

    test "publishes an author-owned ForgeFed lifecycle transition", %{
      conn: conn,
      token: token,
      user: user
    } do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A ticket with a useful lifecycle.",
          "fields" => %{
            "repository" => "https://social.fbxl.net/projects/unfathomably",
            "ticket_kind" => "bug"
          },
          "template" => "software",
          "title" => "Lifecycle test",
          "visibility" => "public"
        })
        |> json_response(200)

      transitioned =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "expected_updated_at" => get_in(created, ["pleroma", "native", "revision"]),
          "state" => "resolved"
        })
        |> json_response(200)

      object = Pleroma.Object.get_by_ap_id(transitioned["uri"])
      assert object.data["state"] == "resolved"
      assert is_binary(object.data["updated"])
    end

    test "does not publish another Update when the lifecycle state is unchanged", %{
      conn: conn,
      token: token,
      user: user
    } do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A ticket whose resolved state is idempotent.",
          "fields" => %{
            "repository" => "https://social.fbxl.net/projects/unfathomably",
            "ticket_kind" => "bug"
          },
          "template" => "software",
          "title" => "Repeated lifecycle test",
          "visibility" => "public"
        })
        |> json_response(200)

      first =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "state" => "resolved"
        })
        |> json_response(200)

      update_count = lifecycle_update_count(first["uri"])

      second =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "state" => "resolved"
        })
        |> json_response(200)

      assert second["uri"] == first["uri"]
      assert lifecycle_update_count(first["uri"]) == update_count
    end

    test "returns the authoritative state when a lifecycle revision is stale", %{
      conn: conn,
      token: token,
      user: user
    } do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A ticket edited from two browser windows.",
          "fields" => %{
            "repository" => "https://social.fbxl.net/projects/unfathomably",
            "ticket_kind" => "bug"
          },
          "template" => "software",
          "title" => "Concurrent lifecycle test",
          "visibility" => "public"
        })
        |> json_response(200)

      initial_revision = get_in(created, ["pleroma", "native", "revision"])
      assert is_binary(initial_revision)

      current =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "expected_updated_at" => initial_revision,
          "state" => "in_progress"
        })
        |> json_response(200)

      current_revision = get_in(current, ["pleroma", "native", "revision"])
      assert is_binary(current_revision)
      refute current_revision == initial_revision

      conflict =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "expected_updated_at" => initial_revision,
          "state" => "resolved"
        })
        |> json_response(409)

      assert conflict["current_state"] == "in_progress"
      assert conflict["current_updated_at"] == current_revision
      assert conflict["error"] =~ "changed in another window"
      assert Pleroma.Object.get_by_ap_id(current["uri"]).data["state"] == "in_progress"

      retried =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "expected_updated_at" => current_revision,
          "state" => "resolved"
        })
        |> json_response(200)

      assert get_in(retried, ["pleroma", "native", "fields", "state"]) == "resolved"
    end

    test "rejects states outside the native family's vocabulary", %{
      conn: conn,
      token: token,
      user: user
    } do
      created =
        conn
        |> post("/api/v1/discovery/native-objects", %{
          "content" => "A listing awaiting a response.",
          "fields" => %{
            "currency" => "CAD",
            "latitude" => "43.6532",
            "listing_type" => "offer",
            "longitude" => "-79.3832",
            "price" => "25.00"
          },
          "template" => "markets",
          "title" => "Marketplace offer",
          "visibility" => "public"
        })
        |> json_response(200)

      response =
        conn
        |> recycle()
        |> assign(:user, user)
        |> assign(:token, token)
        |> patch("/api/v1/discovery/native-objects/#{created["id"]}/state", %{
          "state" => "resolved"
        })
        |> json_response(422)

      assert response["error"] == "Invalid lifecycle state"
    end
  end

  defp lifecycle_update_count(object_id) do
    Pleroma.Activity
    |> where([activity], fragment("?->>'type' = 'Update'", activity.data))
    |> where(
      [activity],
      fragment("?->'object'->>'id' = ?", activity.data, ^object_id)
    )
    |> select([activity], count(activity.id))
    |> Pleroma.Repo.one()
  end
end

# end of test/pleroma/web/mastodon_api/controllers/native_object_controller_test.exs
