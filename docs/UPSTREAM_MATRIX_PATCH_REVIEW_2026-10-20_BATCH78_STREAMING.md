# Upstream matrix patch review: streaming and search

Date: 2026-10-20

## Misskey

Reviewed Misskey current head and the five latest commits. Head commit
`8802b29c1336a29c39dfcdd98a1045b9bdef36e6` improves streaming fanout and
connection resource limits. Its reusable lessons are to avoid repeated note
packing for antenna deliveries, coalesce per-user activity tracking across
multiple WebSocket connections, and terminate a slow connection when its
outbound buffer grows beyond a bounded size. The latest stream changes also
cap incoming frames and disable per-message compression.

Unfathomably's Phoenix handler does not expose the same `bufferedAmount`
interface as Misskey's WebSocket library. The BE therefore applies the
transferable part at its own fanout boundary: the Mastodon WebSocket process
checks its pending mailbox before handling each message and closes only that
socket when more than 256 messages are queued. `terminate/2` removes its stream
subscriptions. This bounds queued handler work, not Cowboy's transport-byte
buffer; those are distinct limits.

The shared renote-reaction helper and antenna packing refactor are specific to
Misskey's packed-note and antenna event model. No equivalent hot path was
identified in this handler. The frame-size and compression settings were not
changed because their correct Phoenix/Cowboy options and protocol impact need a
separate transport-level qualification.

Other recent Misskey commits in the fetched window were translation, changelog,
version, and unrelated fixes. They did not justify additional ports in this
batch.

## Lemmy

- `75c14a94fe4aaad58d534491ab488b983b49f48b` prevents caching of private RSS
  feeds. This is specific to Lemmy's authenticated RSS route; it does not map
  to the public ActivityPub collection and timeline routes reviewed here.
- `0067b6059ef9de5fcbb40fdc2ba33963b238994d` fixes combined liked/saved post
  filters where comment rows also carry a post ID. The local search and status
  collections do not use this combined table shape.
- `fc640cf86a130bc897d83dbd06d84c3c7d9b16e3` updates Rust and Extism versions;
  it is dependency maintenance, not an interoperable behavior change.

## Mbin, PeerTube, Discourse, and Friendica

- Mbin's latest commits in this window are layout helpers, sidebar sizing,
  session-handler migration, documentation, and release metadata.
- PeerTube's latest five commits are translation updates.
- Discourse's latest changes are admin workflow/voice/gamification list
  presentation, not ActivityPub behavior.
- Friendica's latest source window includes Mastodon conversation API changes
  over Friendica's local `mail` table. Unfathomably's Mastodon conversations
  are built from ActivityPub `Participation` and conversation contexts, so the
  Friendica-specific storage rewrite is not directly portable.

No tests, build, or deployment were run for this audit batch.
