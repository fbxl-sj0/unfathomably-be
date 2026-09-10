# Unfathomably native federation workflow catalog
# ------------------------------------------------
#
# File: native_workflow_catalog.ex
#
# Purpose:
#   Describe the specialized federation workflows supported by this server in
#   a stable, provider-neutral form that clients can present to ordinary users.
#
# Responsibilities:
#   - keep supported native families aligned with backend capabilities
#   - identify the ecosystems and object shapes represented by each family
#   - describe safe local participation actions without listing remote servers
#
# This file intentionally does not discover instances, contact remote
# providers, resolve objects, or establish federation relationships.

defmodule Pleroma.Web.ActivityPub.NativeWorkflowCatalog do
  @moduledoc false

  @workflows [
    %{
      family: "books",
      platforms: ["BookWyrm"],
      objects: ["books", "editions", "shelves", "reviews", "reading activity"],
      participation: ["find books", "follow readers", "review", "shelve", "track reading"]
    },
    %{
      family: "culture",
      platforms: ["NeoDB"],
      objects: ["catalog items", "collections", "ratings", "reviews"],
      participation: ["find works", "follow reviewers", "rate", "review", "collect"]
    },
    %{
      family: "audio",
      platforms: ["Funkwhale", "Castopod"],
      objects: ["artists", "albums", "tracks", "podcasts", "libraries", "playlists"],
      participation: ["listen", "follow creators", "favourite", "share recordings"]
    },
    %{
      family: "video",
      platforms: ["PeerTube", "Owncast"],
      objects: ["channels", "videos", "playlists", "live streams"],
      participation: ["watch", "follow channels", "comment", "react", "share video"]
    },
    %{
      family: "photo",
      platforms: ["Pixelfed"],
      objects: ["photographs", "albums", "image descriptions"],
      participation: ["browse", "follow photographers", "reply", "favourite", "share photos"]
    },
    %{
      family: "events",
      platforms: ["Mobilizon", "Gancio", "WordPress Event Bridge"],
      objects: ["events", "places", "organizers", "participation records"],
      participation: ["find events", "follow organizers", "RSVP", "comment", "create events"]
    },
    %{
      family: "groups",
      platforms: [
        "Lemmy",
        "MBin",
        "PieFed",
        "NodeBB",
        "Discourse",
        "Friendica",
        "Hubzilla",
        "FediGroups",
        "Bonfire"
      ],
      objects: ["communities", "forums", "channels", "topics", "moderation activity"],
      participation: ["find communities", "follow or join", "post", "reply", "moderate"]
    },
    %{
      family: "marketplace",
      platforms: ["Flohmarkt"],
      objects: ["classified advertisements", "offers", "requests", "seller profiles"],
      participation: [
        "browse listings",
        "contact sellers",
        "offer",
        "request",
        "publish listings"
      ]
    },
    %{
      family: "routes",
      platforms: ["Wanderer"],
      objects: ["routes", "trails", "geographic data", "GPX tracks"],
      participation: ["find routes", "inspect maps", "follow authors", "share routes"]
    },
    %{
      family: "models",
      platforms: ["Manyfold"],
      objects: ["3D models", "files", "collections", "creators"],
      participation: ["find models", "inspect files", "follow creators", "share models"]
    },
    %{
      family: "development",
      platforms: ["ForgeFed", "Forgejo", "Gitea", "GitLab", "Vervis"],
      objects: ["projects", "repositories", "issues", "merge requests", "commits"],
      participation: ["follow projects", "inspect issues", "reply", "share development activity"]
    },
    %{
      family: "coordination",
      platforms: ["Bonfire ValueFlows", "mutual-aid federation", "ActivityPods"],
      objects: ["offers", "needs", "resources", "intentions", "processes", "proposals"],
      participation: [
        "find needs",
        "offer help",
        "request help",
        "coordinate",
        "publish intentions"
      ]
    },
    %{
      family: "games",
      platforms: ["Castling.club"],
      objects: ["chess games", "players", "positions", "moves", "challenges"],
      participation: ["find players", "inspect games", "follow play", "join challenges"]
    },
    %{
      family: "longform",
      platforms: ["WriteFreely", "WordPress", "Flipboard", "RSS and Atom publishers"],
      objects: ["articles", "blogs", "newsletters", "feed entries"],
      participation: ["read", "follow authors", "reply", "share articles"]
    },
    %{
      family: "bookmarks",
      platforms: ["Postmarks"],
      objects: ["bookmarks", "links", "notes", "tags"],
      participation: ["find links", "follow curators", "save", "annotate", "share bookmarks"]
    },
    %{
      family: "publishing",
      platforms: ["ZenPub", "Ibis", "XWiki", "CommonsPub"],
      objects: ["publications", "documents", "chapters", "knowledge resources"],
      participation: ["read", "follow publishers", "discuss", "share publications"]
    }
  ]

  @workflow_paths %{
    "audio" => %{
      creation: ["choose an audio file", "preview and describe the recording", "publish"],
      actions: ["listen", "favourite", "reply", "follow the artist"]
    },
    "video" => %{
      creation: ["choose a video file", "preview and describe the video", "publish"],
      actions: ["watch", "comment", "react", "share"]
    },
    "longform" => %{
      creation: ["write the article", "add publishing details", "publish"],
      actions: ["read", "reply", "follow the author", "share"]
    },
    "photo" => %{
      creation: ["choose photographs", "preview and describe the images", "publish"],
      actions: ["view full size", "reply", "favourite", "share"]
    },
    "books" => %{
      creation: [
        "find or identify the book",
        "choose a private shelf or reading progress",
        "publish only when reviewing"
      ],
      actions: ["add to shelf", "track progress privately", "rate or review", "discuss"]
    },
    "bookmarks" => %{
      creation: ["paste the page address", "add an annotation", "publish"],
      actions: ["open the page", "save", "discuss", "share"]
    },
    "groups" => %{
      creation: ["name the community", "set access and posting rules", "create"],
      actions: ["join or follow", "read discussions", "post", "moderate"]
    },
    "events" => %{
      creation: ["describe the event", "pick its time and place", "publish"],
      actions: ["RSVP", "discuss", "follow the organizer", "share"]
    },
    "marketplace" => %{
      creation: [
        "choose offer or request",
        "add photos, details, price, and approximate area",
        "publish"
      ],
      actions: ["save privately", "message the seller in context", "update availability", "share"]
    },
    "routes" => %{
      creation: ["choose a GPX file", "review and describe the route on a map", "publish"],
      actions: ["view map", "download GPX", "track route privately", "discuss"]
    },
    "models" => %{
      creation: ["choose a model file", "preview the model", "describe and publish"],
      actions: ["inspect geometry", "download files", "track print state privately", "discuss"]
    },
    "development" => %{
      creation: ["name and describe the project", "create the project", "file an issue"],
      actions: ["inspect project", "file issues", "resolve or reopen issues", "discuss"]
    },
    "coordination" => %{
      creation: ["choose offer or request", "describe the help, place, and time", "publish"],
      actions: ["save privately", "respond in context", "coordinate", "discuss"]
    },
    "games" => %{
      creation: ["choose an opponent", "send a challenge", "move pieces on the board"],
      actions: ["make a legal move", "see opponent moves live", "inspect the board", "discuss"]
    },
    "culture" => %{
      creation: ["find the work", "track or rate it privately", "publish only when reviewing"],
      actions: ["track privately", "rate or review", "collect", "discuss"]
    },
    "publishing" => %{
      creation: ["describe the publication", "upload or link the document", "publish"],
      actions: ["read", "download", "discuss", "follow the publisher"]
    }
  }

  @spec render() :: %{version: pos_integer(), workflows: [map()]}
  def render do
    workflows =
      Enum.map(@workflows, fn workflow ->
        Map.merge(workflow, Map.fetch!(@workflow_paths, workflow.family))
      end)

    %{version: 2, workflows: workflows}
  end
end

# end of native_workflow_catalog.ex
