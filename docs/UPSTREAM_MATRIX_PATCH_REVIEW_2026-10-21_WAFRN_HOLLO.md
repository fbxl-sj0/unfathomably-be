# WAFRN and Hollo Current-Head Review, 2026-10-21

## Ref refresh

- WAFRN `main`: `eb538e20402244b9335f6548369cb658d8beb9da`, unchanged from the
  local head receipt when queried through Codeberg's read-only API.
- Hollo `main`: `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081`, unchanged from the
  local head receipt when queried through GitHub's read-only API.
- The WAFRN head is a merge whose patch contains 127 patch entries. Four
  behaviorally relevant exact WAFRN commits were patch-reviewed here; this is
  not a claim that every commit in that merge was individually reviewed.

## WAFRN patch dispositions

- `8797c753a991241f4518560ed3a1c0e17aba711a`: removes the nonstandard
  `Algorithm` HTTP header and no longer includes an `algorithm` pseudo-header
  in its outgoing signature base, while retaining `algorithm="rsa-sha256"` in
  the legacy Signature parameter. The local legacy verifier documents and
  implements the algorithm parameter as optional. No receiving-side change is
  justified; outbound signing was not loosened.
- `835a6675f1d2c023c7591224b650370704a5ff9b`: repairs missing reply ancestry
  from a Bluesky mirror only when the mirror record binds back to the expected
  ActivityPub post ID. Local ATProto thread repair already fetches the post
  thread with a bounded ancestor count, validates the requested child URI, and
  rejects mismatched parent links/cycles. No duplicate fallback was added.
- `78873ce62931f935264b2d9b60fd950ebe01eeb9`: stores an inaccessible-parent
  placeholder as a DirectMessage and may revise the reply relationship. This
  changes local visibility semantics and is not safe to port without a separate
  product/privacy design.
- `5fcfaf333f41ecafb84896f7651b623cb2668189`: removes a poll/questions eager
  join from a WAFRN Sequelize post lookup and performs a separately ordered poll
  query. This is a plausible query-shape lesson, but no equivalent hot local
  query or plan has been established; defer rather than adding speculative
  queries.

## Hollo patch disposition

- `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081` replaces Hollo's Node HTTP
  adapter with `srvx`, preserving streaming requests, validating forwarded host
  values, cancelling SQL on client disconnect, and coordinating HTTP/worker
  shutdown. These behaviors are implemented around Hono, `srvx`, and
  `postgres.js`; the local backend uses Plug/Cowboy and Ecto. The local
  `RemoteIp` plug resolves forwarded client addresses only from configured
  trusted socket peers and does not consume `X-Forwarded-Host`. No direct
  server rewrite or broader proxy trust was justified from this patch.

## State

- No source change arose from these comparisons.
- Streams' singleton `object`-array normalization remains implemented but
  unqualified; no tests, builds, lint, synchronization, or deployment ran.
- The 53-ref/52-project local matrix snapshot remains the last full inventory.
  Only WAFRN and Hollo refs were refreshed over HTTP in this batch; overall
  current-head review and receipt reconciliation remain incomplete.
