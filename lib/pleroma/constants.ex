# Pleroma: A lightweight social networking server
# Copyright Â© 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only
# File: constants.ex
# Purpose: Define shared protocol vocabulary and immutable application constants.
# Responsibilities: Keep validation and side-effect type sets consistent.
# Excludes: Runtime configuration and object persistence.

defmodule Pleroma.Constants do
  use Const

  const(as_public, do: "https://www.w3.org/ns/activitystreams#Public")

  const(object_internal_fields,
    do: [
      "reactions",
      "reaction_count",
      "likes",
      "like_count",
      "announcements",
      "announcement_count",
      "emoji",
      "context_id",
      "deleted_activity_id",
      "pleroma_internal",
      "generator",
      "assigned_account",
      "rules",
      "content_type",
      "_pleroma_reaction_type",
      "_pleroma_listen_track_ap_id",
      "language",
      "participations",
      "participation_count",
      "participation_request_count",
      "location_id",
      "quoteRequest",
      "quoteState",
      "quoteTargetActor",
      "_unfathomably_native"
    ]
  )

  # Release notes are mutable static text. Serving them through the same static
  # allowlist prevents the frontend fallback from returning its HTML shell.
  const(static_only_files,
    do:
      ~w(index.html robots.txt changelog.txt static static-fe finmoji emoji packs sounds images instance sw.js sw.mjs sw-pleroma.js manifest.webmanifest favicon.png schemas doc embed.js embed.css crypto-random-uuid.js)
  )

  const(status_updatable_fields,
    do: [
      "source",
      "tag",
      "updated",
      "emoji",
      "content",
      "summary",
      "sensitive",
      "attachment",
      "generator",
      "interactionPolicy",
      "language",
      "startTime",
      "endTime",
      "joinMode",
      "location",
      "location_id",
      "location_provider",
      "name",
      "url"
    ]
  )

  const(status_object_types,
    do: [
      "Note",
      "Question",
      "Audio",
      "Video",
      "Event",
      "Article",
      "Page"
    ]
  )

  const(updatable_object_types,
    do: [
      "Note",
      "Question",
      "Audio",
      "Video",
      "Image",
      "Event",
      "Article",
      "Page"
    ]
  )

  const(actor_types,
    do: [
      "Application",
      "Factory",
      "Group",
      "Library",
      "Organization",
      "PatchTracker",
      "Person",
      "Project",
      "ReleaseTracker",
      "Repository",
      "Roadmap",
      "Service",
      "Team",
      "TicketTracker",
      "Workflow"
    ]
  )

  const(activity_types,
    do: [
      "Accept",
      "Add",
      "Announce",
      "Answer",
      "ApproveReply",
      "Apply",
      "Assign",
      "Block",
      "ChatMessage",
      "ChooseAnswer",
      "Create",
      "Delete",
      "Dislike",
      "EmojiReact",
      "Edit",
      "FeatureRequest",
      "Flag",
      "Follow",
      "Grant",
      "Invite",
      "Join",
      "Leave",
      "Like",
      "Listen",
      "Lock",
      "Move",
      "Offer",
      "Push",
      "QuoteRequest",
      "Read",
      "Reject",
      "Remove",
      "Resolve",
      "Revoke",
      "Undo",
      "Update",
      "View"
    ]
  )

  const(allowed_activity_types_from_strangers,
    do: [
      "Announce",
      "Block",
      "Create",
      "Dislike",
      "EmojiReact",
      "Flag",
      "Follow",
      "Join",
      "Leave",
      "Like",
      "Offer",
      "Read",
      "View"
    ]
  )

  # basic regex, just there to weed out potential mistakes
  # https://datatracker.ietf.org/doc/html/rfc2045#section-5.1
  const(mime_regex,
    do: ~r/^[^[:cntrl:] ()<>@,;:\\"\/\[\]?=]+\/[^[:cntrl:] ()<>@,;:\\"\/\[\]?=]+(; .*)?$/
  )

  const(upload_object_types, do: ["Document", "Image"])

  const(activity_json_canonical_mime_type,
    do: "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\""
  )

  const(activity_json_accept_header,
    do:
      "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\", application/activity+json, application/json"
  )

  const(activity_json_mime_types,
    do: [
      "application/ld+json; profile=\"https://www.w3.org/ns/activitystreams\"",
      "application/activity+json"
    ]
  )

  const(public_streams,
    do: ["public", "public:local", "public:media", "public:local:media"]
  )
end

# end of constants.ex
