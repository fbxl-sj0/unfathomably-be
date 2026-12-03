# Upstream matrix delta review, continued

This note records patch-level dispositions made while resuming the seven-day
matrix audit. The matrix remains incomplete; these entries do not close a
whole platform lane unless stated.

## Reviewed current-head changes

- Flohmarkt PR #994 accepts ActivityPub actor `url` values as strings or Link
  lists and prefers an HTML link. The backend actor URL reader already accepts
  strings, maps, and lists and selects a usable URL by path depth. No input-shape
  regression was demonstrated; explicit HTML-link preference remains a
  candidate for a fixture-backed comparison, not an assumed defect.
- Mastodon `6e5cee310ecbff4af1d457b9d13fe56d67ac9112` removes the app-specific
  redirect parameter from account-confirmation email links. This is a Mastodon
  signup-client flow rather than a demonstrated shared ActivityPub behavior;
  no port selected.
- Owncast `68fac96cf70cbb45d472de1e242e3fb063c657da` updates OpenAPI/schema
  dependencies in its developer-tools module only. It does not change the
  server's federated activity handling; no port selected.
- Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e` removes a PocketBase
  month predicate that hid notifications in seven months of the year. A search
  of canonical FE/BE found no equivalent `created<=@month` filter; no local
  behavior change was needed.
- Hollo `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081` replaces its Node HTTP
  adapter and adds request lifecycle, static-serving, and reverse-proxy
  hardening. Its Node `srvx` integration is not portable to Phoenix/Cowboy, but
  the request-streaming review exposed the separate digest defect below.

## Implemented finding

- Canonical `Pleroma.Web.Plugs.DigestPlug` previously hashed only the terminal
  body chunk after `Plug.Conn.read_body/2` returned `{:more, ...}` for earlier
  chunks. That could reject a valid Content-Digest for a large but permitted
  inbox request. It now incrementally updates a SHA-256 context in connection
  private state, clears it after completion, and never stores a duplicate body.
  A regression test exercises a multi-call body read. Qualification is pending.

Upstream references:

- [Flohmarkt PR #994](https://codeberg.org/flohmarkt/flohmarkt/pulls/994)
- [Mastodon 6e5cee3](https://github.com/mastodon/mastodon/commit/6e5cee310ecbff4af1d457b9d13fe56d67ac9112)
- [Owncast 68fac96](https://github.com/owncast/owncast/commit/68fac96cf70cbb45d472de1e242e3fb063c657da)
- [Wanderer 298d336](https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e)
- [Hollo e1523e6](https://github.com/fedify-dev/hollo/commit/e1523e6f9971b35dbff27017fb4d8a2bfc9b1081)

## Additional Mastodon UI disposition

- Mastodon `b200f1e13d4de3ef46025002eaae62450c6b261e` combines account and domain blocks into a tabbed Blocks page and redirects the previous domain-block route. The canonical FE currently exposes separate route, settings, navigation, hotkey, and footer entry points. This is a viable UX consolidation, but it changes several public UI paths and is not a protocol correctness fix. Deferred from the current BE repair batch; retain the redirect requirement if selected for a later FE implementation.
