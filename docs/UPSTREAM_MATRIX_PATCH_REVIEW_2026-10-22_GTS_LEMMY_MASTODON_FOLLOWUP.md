# Current-head follow-up: GoToSocial, Lemmy, Mastodon (2026-10-22)

## GoToSocial

- Official `main` still resolves to `311cecaeb6e302509c847d20e21185a7ec41d28d`.
- The patch requires the requested, initial, canonical, `url`, and `attributedTo` identity URIs in account/status dereferencing to share a punycode-normalized host.
- Local account construction starts with `Fetcher.fetch_and_contain_remote_object_from_id/1`, rejects tombstones, and validates public-key ownership before mapping the actor. The shared fetcher already checks requested/fetched/canonical identifiers and object actor origin; the ingress normalizer also aligns `actor` and `attributedTo` on its path.
- No blanket multi-URI host rejection is selected yet. Local fetch deliberately supports verified canonical redirects and migration aliases, while ActivityPub attribution can legitimately identify collaborators. A concrete mixed-host object that passes all existing checks is still needed before tightening this boundary. Keep this security candidate open; do not count it closed or implemented.

## Lemmy

- Patch-reviewed `75c14a94fe4aaad58d534491ab488b983b49f48b` (`Prevent caching of private RSS feeds`). It marks personalized front-page, notification, and moderator-log RSS responses `Cache-Control: private` while leaving public feeds cacheable.
- The local route/controller surface checked does not expose equivalent personalized RSS endpoints; public account feeds are a different contract. No speculative cache-header change was made.

## Mastodon

- Official `main` is still `9390d7d2f285926260c3c5c0b4fd06c726aebc70` (`Fix superfluous scrollbars in media modal and search results page`).
- The local modal root already applies horizontal overflow clipping. The search-result refactor depends on Mastodon's `ScrollableList` component tree and has no confirmed one-to-one Soapbox component to patch. No UI code change was selected.

## Iceshrimp.NET media-preview qualification

- The current canonical audit status records the linear-light resize adaptation for the opt-in media-preview proxy, derived from commit `4457e0a2bb929e51eaca9b2687659ccc19fc4875`.
- A focused run of `media_preview_command_boundary_test.exs` and `media_proxy_controller_test.exs` did not reach ExUnit. After correcting Windows shell/PATH handling without installing tools, dependency `:majic` failed to compile because Erlang `ei.h` is absent. This is an environment blocker, not a passing test or a source failure. No further toolchain installation was attempted.

No BE/FE runtime source or changelog changed in this batch. No matrix lane, source-head, or historical-ledger count is closed by these scoped checks.