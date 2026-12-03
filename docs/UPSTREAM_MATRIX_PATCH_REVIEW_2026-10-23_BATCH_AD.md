# Upstream Matrix Patch Review 2026-10-23 Batch AD

## Scope

Revalidated Discourse commit `a18e8ffbe6d577fdae6a054256dac71462186a47`,
"FIX: Prevent duplicate chat sends during message preparation (#43973)".
The exact upstream patch is available at
https://github.com/discourse/discourse/commit/a18e8ffbe6d577fdae6a054256dac71462186a47.
This row covers Native API/UI candidates `native-api-ui-004` and
`native-api-ui-021`.

## Disposition

The local chat composer claims `sending.current` synchronously before starting
the mutation, so Enter and the send button share one exclusion guard while
message preparation is pending. A failed request restores its submitted text
and attachments and releases the guard for a retry. Conversation changes do
not leak the prior conversation's submission state.

The query/cache owner assigns each optimistic message a request-scoped pending
ID. Failure removes only that request's placeholder; acknowledgements preserve
socket-delivered messages and newer chat previews. This matches the upstream
intent without overwriting newer streamed state.

The FE `CHANGELOG.md` already records synchronous send ownership and failure
recovery at lines 1102-1103. No duplicate entry was added.

## Focused qualification

The canonical FE source files match the isolated qualification capture:

- `src/features/chats/components/chat.tsx`:
  `F5581773DF0D561506DEAE7C6FC7E12BFD1D988D7DA7E9801D8FCCE407053554`
- `src/features/chats/components/chat-send-lifecycle.test.tsx`:
  `1FA5C1154AD9384A493730E45CF6C2CAC1FAF0FBA8CFC46C90EC2F1E6C02D0A7`
- `src/queries/chats.ts`:
  `F30901AE90BAE8D999062A28D5C65CB23EBD99104957604BDBEA7FF457C874A2`
- `src/queries/chat-send-ownership.test.tsx`:
  `01C5EB9A2CC6AB395571E14F28EF6FFEB83FC99070EAE29DE45391C0C6966CE7`
- `src/utils/chat-message-cache.ts`:
  `84CE29451DD6E7E054EAD9A242EF1AA58033B9A52CF5F47E8ACCA045F9CF9038`
- `src/utils/chat-message-cache.test.ts`:
  `50034588EC178C88E1DDC34150E7421C21505E901F4710841F90C37B83AB1FEF`

Command:

```text
corepack yarn vitest run --maxWorkers=1 src/features/chats/components/chat-send-lifecycle.test.tsx src/queries/chat-send-ownership.test.tsx src/utils/chat-message-cache.test.ts
```

Result: 3 files and 36 tests passed. The captured log SHA256 is
`4C4705F03D65CB7DA7E77DB5D1A1243CD5DC27ADB3D46A2CF1CED6C57EE43917`.
This is focused candidate evidence; FE strict release qualification remains
pending. The host Node is 24.16.0 while `.tool-versions` pins 26.12.1.

The exact CSV row is now
`native_chat_submission_and_cache_ownership_focused_qualified_release_pending`.
The Native API/UI tally moves from 1,369 dispositioned / 43 open-revalidation
to 1,370 / 42 / 1,412 total. No product source or live node changed in this
review.
