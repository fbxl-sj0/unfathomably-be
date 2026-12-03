# Upstream matrix patch review: batch 33

Date: 2026-10-19

## Wanderer private-record access review

Wanderer's current changelog documents an unauthenticated IDOR affecting
`GET /activitypub/trail/{id}` and `GET /activitypub/comment/{id}` in v0.19.3,
plus later fixes making remote trails, lists, and comments respect the
visibility and sharing settings of their parent record. The finding is
relevant to Unfathomably's federated object and Worlds surfaces.

The equivalent local paths inspected already enforce the required boundary:

- `ActivityPubController.object/2` derives the requested object URI, loads the
  object, and checks `Visibility.visible_for_user?/2` before rendering it.
  Anonymous requests are evaluated with a nil user; invisible objects do not
  reach `ObjectView`.
- `ActivityPubController.marketplace_item/2` additionally binds the object to
  the requested local seller and checks visibility before producing the
  marketplace representation.
- `NativeObjectController.route_preview/2` checks visibility before reading
  route geometry, so a token with an unrelated scope cannot use preview to
  retrieve private geometry.
- `WorldObjectState.get/2` and `list/2` scope reads to the current user's
  `user_id`; `list_public/2` filters on `public: true` rather than sharing
  private progress and notes by default.

No matching authorization defect was found in these paths, so no code or
product-changelog change was made. This was a source-level review of the
ActivityPub object, marketplace-item, route-preview, and workspace-state
boundaries. It does not claim an exhaustive audit of every Worlds controller
or a runtime authorization test.

Primary upstream evidence:

- [Wanderer changelog: v0.19.3 IDOR fix and later visibility fixes](https://github.com/open-wanderer/wanderer/blob/dev/CHANGELOG.md)
- [Wanderer federation documentation](https://wanderer.to/develop/federation)

Local source references:

- `lib/pleroma/web/activity_pub/activity_pub_controller.ex:192`
- `lib/pleroma/web/activity_pub/activity_pub_controller.ex:206`
- `lib/pleroma/web/mastodon_api/controllers/native_object_controller.ex:163`
- `lib/pleroma/world_object_state.ex:80`
- `lib/pleroma/world_object_state.ex:89`
- `lib/pleroma/world_object_state.ex:101`

No tests, builds, or deployment were performed for this source-level audit.

## SSRF comparison follow-up

Wanderer's changelog also records an unauthenticated SSRF in its trail-download
endpoint. The local route-preview path does not accept a URL from the API
caller: it derives a GPX URL from an already-visible object, restricts it to a
public remote host, and bounds request duration and response size. The fetch
uses `public_only: true`; the HTTP stack delegates redirects to its validating
middleware, and the adapter tests assert that public-only mode disables
automatic redirects. The redirect regression test also confirms a redirect to
`127.0.0.1` is rejected before the destination adapter runs.

No equivalent SSRF path was found in route preview, so no patch was made. This
comparison covers route preview, not every endpoint that can perform outbound
HTTP.

Additional local source references:

- `lib/pleroma/web/activity_pub/route_preview.ex:169`
- `lib/pleroma/web/activity_pub/route_preview.ex:183`
- `lib/pleroma/http.ex:83`
- `test/pleroma/http/adapter_helper/hackney_test.exs:39`
- `test/pleroma/http/activitypub_document_test.exs:113`
