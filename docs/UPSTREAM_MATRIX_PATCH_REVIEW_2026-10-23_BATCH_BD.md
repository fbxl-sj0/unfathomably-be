# Upstream patch review - Batch BD

Date: 2026-10-23
Scope: Discourse commit `ba74bb404ab4439f5b1f0204e848d62099db8ae1`.

## Upstream behavior

The exact official diff adds category-chat recipient authorization to both chat-message publication and MessageBus group resolution. Read-restricted category channels publish only to category-permission groups. The group resolver intersects those groups with configured chat eligibility, while handling anonymous and everyone groups explicitly. The one-file regression verifies delivery to the restricted category audience. Diff URL: https://github.com/discourse/discourse/commit/ba74bb404ab4439f5b1f0204e848d62099db8ae1.diff. The downloaded official diff is 5,201 bytes and matches the ledger SHA256 `cd5739434ff61a0f095fcb99ae80505cbe75766997dce7342714a7c6895c3e2e`.

## Native surface comparison

The BE has private direct and group messages, but no category-chat channel or category-specific chat permission groups. Chat updates use per-user topics, `MessageReference` recipient identity, and the `read:chats` OAuth scope. Status update delivery applies object audience checks separately from topic subscription. Adding Discourse's category-group MessageBus hook would create a different permission model without a native caller.

The current regressions exercise the corresponding native boundaries: status audience rejection at authenticated group/source stream renderers, chat-only versus status-only OAuth scopes, recipient-bound native chat delivery, and chat scope behavior over the websocket wire. This closes the native comparison without claiming category-chat equivalence.

| File | SHA256 |
| --- | --- |
| `lib/pleroma/web/streamer.ex` | `68d53cbecf85a2857cdef60368cccf76ec592fa71f28ec9dbdd43fa60eed57fb` |
| `lib/pleroma/web/mastodon_api/websocket_handler.ex` | `e8c7c51f1dd2d47ef72008338f174308c5f4378269354a87df1f0442a4280348` |
| `lib/pleroma/web/channels/user_socket.ex` | `beb5c4ce8b455222ff5939b6539dd9c7a422b769197360f94a8bf6fe1df17770` |
| `test/pleroma/web/streamer_visibility_boundary_test.exs` | `de264829c8365f2269454d5d65a738314095378424bd6327f476d625fb95d8ee` |
| `test/pleroma/web/streamer_scope_parity_test.exs` | `a9df6e960b2cde4420e3803ff6917f56962dd4ca56fc64c844beabce9d7561bb` |
| `test/pleroma/web/native_stream_delivery_test.exs` | `487d261e70b122ededc9982ec260fb9aed4ad069929c266fe81c434f40df8288` |
| `test/pleroma/integration/streaming_scope_wire_test.exs` | `8d5496680167bb6f926316bf8fbe56f70572c1b9e1831a9b2ea3be347ba21300` |

The user-selected shared group-cursor test is included in the captured source at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`; it is not part of this focused invocation.

## Qualification

Formatting passed. The focused current-source test invocation exited 0 with 86 passing tests. `UNFATHOMABLY_QUALIFICATION_REPORT=1` suppresses the empty exit-time ExUnit autorun documented by the test helper. Test log SHA256: `7a2654d130f4077379e85c57b14d60ff4b0c7d8f8fb3cbab761f2137f3e827eb`; receipt SHA256: `4177829b9b44c7bf6a310647fd064ad934b4424b26d6efd1ac71b1b766299b1e`.

The isolated runner used PostgreSQL 16, one CPU, OTP 29.0.3 and Elixir/Mix 1.20.1. The project pins OTP 29.1.1. Existing receiver-worker compiler warnings and missing optional timezone data appeared in the log; this was not a warnings-as-errors or full-suite run. Global BE/FE release qualification, the complete signed-wire matrix, cross-node HA and rollout remain pending.

Disposition: no direct native category-chat port; the current native stream-scope and audience boundary is scoped-qualified. Release and HA verification remain pending.