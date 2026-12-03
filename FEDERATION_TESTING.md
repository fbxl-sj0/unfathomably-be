# Unfathomably Backend Federation Testing

This backend test regime borrows the useful habits from larger federated
projects without copying their tooling wholesale.

The dated runtime evidence ledger for the current specialized-object matrix is
[`docs/NATIVE_WORKFLOW_RUNTIME_AUDIT_2026-08-29.md`](docs/NATIVE_WORKFLOW_RUNTIME_AUDIT_2026-08-29.md).
It records the human workflow, stock application state, wire, and lifecycle
result separately so protocol acceptance cannot stand in for a usable feature.

## Lanes

The current wide-matrix inventory contains 52 execution lanes: 46 selectable
local peer adapters and six separate public-target checks. These are lane
invocations, not 52 unique platform names; a platform may be represented in
both the local-peer and public-target modes. The current checkout has 53
smoke-script files, which is not the lane count: the wide public-target script
executes six separately reported checks, while shared safety and bridge scripts
are not selectable peer adapters. The 53-row software-source census is a
separate inventory. The public
[`guysoft/fedigroup`](https://github.com/guysoft/fedigroup) repository is a
candidate implementation. Its README describes a federated simple-group
service, but the hosted `fedigroups.social` service is not confirmed to run
this code. Keep the hosted behavior lane in scope while counting its mapping
as unverified.

The release gate combines 15 standalone local-peer adapters with the wide
runner's 31 default local adapters, plus all six public-target checks. Its
complete default therefore covers the 46 local adapters and six public checks;
`qualification-matrix-selection.test.sh` guards this 52-lane union.

### PeerTube over public HTTPS

The 2026-11-07 owned public fixture passed the complete native browser and
federation lifecycle and strict public-matrix mode without `--allow-partial`.
This includes PeerTube comments and their Deletes on an Unfathomably-authored
video, numeric comment-policy interoperability, and verified reverse unfollow.
The strict public result is 23 passed capabilities, three inherent unsupported
text-community/moderation capabilities, zero failed and zero untested.

See [`README-public-companion.md`](build_scripts/README-public-companion.md) for
the raw-evidence producer and strict replay procedure. Proof is bound to the
selected owned actor, mounted BE sources and FE artifact identity. It does not
qualify an unrelated curated instance or replace the shared safety gate.

`PEERTUBE_PUBLIC_ORIGINS=1` selects real operator-owned HTTPS origins for the
existing native PeerTube harness. Supply distinct `SMOKE_BE_ORIGIN` and
`PEERTUBE_ORIGIN` values on port 443, an explicit RFC1918
`SMOKE_BIND_ADDRESS`, and gateway routes to `BE_PORT` and `PEERTUBE_PORT`.
The advertised names must resolve normally; Docker proxy aliases are separate.
Syntax validation with `PEERTUBE_SMOKE_VALIDATE_ORIGINS=1` allocates no fixture
or services, but does not replace live DNS and certificate checks.

Public mode retains PeerTube's fetch protection, removes the private smoke CA
override from the peer, and enables normal browser certificate verification.
The private fixture mode remains available for isolated development runs.
`PEERTUBE_RUN_PUBLIC_AUDIT=1` additionally exercises the live auditor against
the fixture's own channel while its video still exists. The report is saved
as `public-peertube.json` in the owned fixture directory. It must preserve the
already-established channel follow; the native workflow later tests unfollow.
This option performs actions only on the newly created QA channel and video.

The full native lifecycle also checks PeerTube Like and Undo Like on an
imported Unfathomably-authored video, plus actual follower removal after the
PeerTube unfollow API call. A controlled public run is not evidence that every
curated third-party target passed its separate authenticated checks.

### Matrix result accounting

Use a dedicated audit account rather than sharing a human account with concurrent
clients. The API does not offer conditional follow updates. The public auditor
reads authenticated relationship state, preserves existing follows and pending
requests, and compensates only its own follow attempt when cleanup is enabled.
Cleanup is verified even after a preview fails or a successful join response is
lost. A preserved relationship remains `not_tested` for unfollow coverage; it is
not permission to label a nonexistent Undo as tested. Failed or unconfirmed
favourites do not trigger an unfavourite.

Discovery success does not imply full coverage. The public dispatcher must
propagate the summarizer's exit status even when the auditor process itself
exits successfully. Public reverse-direction checks without an authenticated
peer adapter remain `not_tested` and fail full mode. `--allow-partial` is an
explicit diagnostic option, not release acceptance; it retains those rows and
must still reject any measured failure.

Required native dimensions reported as `not_tested` also fail acceptance.
Measured `unsupported` stock behavior remains distinct. Browser evidence must
include zero error, warning, WebSocket-error, and backend-5xx counters rather
than omitting counters that were not collected. The result-accounting tests use
isolated fake transport, not fake federation acceptance.

### Mutual Aid native workflow acceptance (2026-11-07)

The complete Mutual Aid lane passed against unmodified `mutual-aid.app`
`a4559f8a1a2956537d436bb1f761cf1b5b6c747c` and its ActivityPods provider
`8e0efd6e4df5e8ddde603f38f0b2d4d726acf516`. The provider prerequisite also
passed in the same run. Evidence on CT139 is retained at
`/tmp/unfathomably-mutualaid-full-20261107-r6/`, including `result.json`,
`lane.log`, source guards, the exact matrix parser, and
`matrix-acceptance-20261107.json`.

The real browser discovers an offer through its normal post presentation,
opens the optional coordination details, saves without publishing a status,
sends a private participation request, and starts a contextual discussion.
It also creates an offer, recovers from a stale lifecycle transition, handles
concurrent transitions, and deletes it. Native Pod state verifies the resulting
Create, Update, finished Intent graph, reply cleanup, Delete, and application
revocation. The current parser reports 15 passed checks, seven explicit stock
limitations, and no failed or untested checks. This is one current-source lane
acceptance, not proof that every lane has passed on this candidate.

Browser tasks can reuse prepared packages through
`UNFATHOMABLY_SMOKE_PLAYWRIGHT_NODE_MODULES=/path/to/node_modules`. Both
`playwright` and `playwright-core` must match the requested pinned version.
The helper mounts them read-only and refuses stale or incomplete packages
before launching Docker. Without this option it retains isolated per-run
installation. `qualification-native-browser-runtime.test.py` covers both paths.

### Block synchronization fault acceptance

Private stock Pixelfed testing covers deliberately dropped Block and Undo
deliveries in both directions. The receiver must recover through its native
periodic mechanism using a peer URL learned from real signed traffic, not a
manually inserted repair job or a fabricated relationship. Check application
state as well as signed collection responses, and verify that repair creates
neither timeline entries nor notifications.

The isolated October 18 qualification used stock Pixelfed commit
`b9437e00e4346f8dc8a2a7d1c84bb00120af8dbc`. Receipts `native3667`,
`native3668`, `native3678` and `native3679` passed the four dropped-delivery
cases. Private fixture timestamps were advanced only for the exact owned
relationship or revision marker when exercising the recent-change guard;
production clocks and policy were unchanged. Inbox fault gates were restored
after every case. This is protocol and application-state evidence, not a
browser workflow or production rollout claim.

Follow repair with an ordinary native Undo while the repaired relationship is
still recent. The original Block envelope may legitimately be absent. Require
the Undo's actor, local target and activity origins to validate without
fabricating a historical Block. Replaying an old Undo after periodic cleanup
has already removed the relationship does not prove this immediate lifecycle.
Receipt `native3681-fresh-repaired-undo` passed this fresh lifecycle: the
native Undo removed the repaired relationship with a 21-second-old marker,
without creating its missing Block envelope or an additional notification.

The stock fixture must run with its normal production federation delivery
enabled, strict certificate validation and real queue workers. A successful
signed GET alone does not establish that the peer is sending activities.

The canonical fault driver is
`build_scripts/unfathomably-block-sync-fault-smoke.py`. It reuses an already
provisioned private peer pair; it never builds another image or copies SQL.
Run its Docker-free refusal tests with:

```sh
python3 -Werror build_scripts/unfathomably-block-sync-fault-smoke-test.py
```

Its private JSON configuration names `backend_origin`, `stock_origin`,
`username`, `network`, `backend_container`, `stock_container`,
`proxy_container`, `proxy_config` and `stock_api_file`. Origins must be HTTPS
roots under `.test`. All three containers must have only the named internal
Docker network. The stock API file contains `Token` and `RemoteProfileId` for
the already discovered backend user; protect it as a secret. The driver also
checks each application's actual configured origin before mutation.

```sh
python3 -Werror build_scripts/unfathomably-block-sync-fault-smoke.py \
  --config /private/fixture.json --output /private/new-result \
  --case unfathomably-unblock
```

Cases are `pixelfed-block`, `pixelfed-unblock`, `unfathomably-block` and
`unfathomably-unblock`. Start with both peers agreeing on the opposite native
block state for the selected direction. The driver refuses a missing baseline
rather than fabricating it. Results go into a new private directory, and the
proxy lock prevents concurrent fault injection. Neither a receiver ACK nor an
empty worker queue substitutes for the final application-state assertions.
Add `--fresh-undo` to `pixelfed-block` to verify the subsequent native unblock
before the revision marker is two minutes old. This also requires a newly
stored Undo, no fabricated original Block envelope and no extra notification.

Specialized federation has four separate acceptance layers. A lane only proves
a complete native workflow when all four pass:

1. Wire compatibility: the expected ActivityPub activities and objects cross
   the network without being flattened or rejected.
2. Stock-peer application state: the other platform shows the result in its
   own database and ordinary interface, not merely in an inbox log.
3. Ordinary-user workflow: Unfathomably users complete the task with the
   domain's natural controls. Chess uses a board, routes use a map and GPX,
   events use dates, places and attendance controls, and media uses players or
   galleries. Protocol identifiers, URLs, coordinates, FEN, SAN, and similar
   notation may exist as advanced fallbacks but cannot be the primary path.
4. Lifecycle: the workflow covers the meaningful follow-up operations such as
   updates, replies, reactions, retries, cancellation, deletion, or concurrent
   state changes.

The source contract names every defining human task for every specialized
lane. Browser evidence must come from interaction inside the matching domain
instrument, and every claimed task must remain in the lane's browser sources.
An editor must contain multiple visible controls; photo, audio, video, and
model editors must also contain the file chooser. Renaming a text field or
submit button to sound native is not sufficient. The Castling lane additionally
requires a complete board, legal click or drag movement, and a relevant
authenticated stream frame that updates the opponent's already-open board
without navigation or reload.

The wide matrix parses every runtime `BROWSER_WORKFLOW_RESULT`, not just the
adapter's final summary. Any specialized lane claiming a human workflow or
local authoring must emit browser evidence with at least one completed task,
direct action, natural instrument, and measured interaction. Missing evidence,
browser errors, backend HTTP 5xx responses, or a zero-count result changes the
adapter's effective result to failed even if a later static marker says passed.
Each browser result also reports its authenticated WebSocket connections and
received status update frames. Every run requires a connection, and a platform
cannot report lifecycle success unless its browser runs received at least one
`update` or `status.update` frame. Platform-specific lanes should add stronger
causal checks where possible, as the Castling lane does for the exact opponent
position.
Drivers use a checkpoint immediately before the defining mutation and require
a later streamed status update without a main-frame navigation. This prevents
an earlier unrelated frame, polling response, or automatic page reload from
being presented as live lifecycle behavior.
The wide matrix requires at least one valid `NATIVE_WORKFLOW_STREAM` checkpoint
for every platform reporting lifecycle success and rejects zero update events,
non-zero navigation counts, malformed fields, or missing checkpoint evidence.

The aggregate lifecycle result is being replaced with a dimensioned result as
each stock lane gains deliberate evidence. A promoted lane emits exactly one
`NATIVE_LIFECYCLE_RESULT` covering streaming, edits, understandable errors,
retries, deletes, and concurrency. A dimension may be `not_supported` only
after the harness measures the stock boundary; missing or merely untested
behavior fails the adapter. Castling requires live board updates, stale-turn
rejection, four concurrent signed move redeliveries, and explicit immutable-
game edit and delete limitations. Wanderer requires browser-authored route
creation and editing, no-reload streamed updates, invalid-GPX recovery, four
concurrent signed Update redeliveries, singular stock Trail state, and deletion
from both applications.

The wide matrix also consumes the separate local-origination ledger. For every
specialized lane it requires exactly one result for local authoring, stock-peer
application state, and author-originated lifecycle. Missing, duplicate,
`failed`, or `not_tested` evidence changes the adapter's effective result; it
cannot be hidden by a zero process exit or by a successful reverse-direction
workflow.

The Ghost lane now covers the ordinary long-form publishing instrument rather
than treating generic Note exchange as article support. A browser must enter a
headline and complete article body in the Worlds editor, publish exactly one
native `Article`, receive its authenticated stream update without a reload,
and reopen that Article in an owner-only headline/body editor. The edit must
preserve the canonical identity, audience, and exact editable source while
streaming an authenticated update without a reload. Stock Ghost ActivityPub
1.2.8 retains the original Article because its inbound `Update` handler accepts
actor objects only and ignores Article/Note object updates; the lane records
that peer behavior as `not_supported` rather than mistaking it for a delivery
failure. Visible deletion still removes the retained Article from both
applications. Four concurrent signed Create retries must retain one active
Article, and four concurrent signed Delete retries must retain one terminally
deleted Article without resurrection. Remote Article Update concurrency remains
an explicit stock limitation rather than an untested lifecycle claim.

Each specialized local adapter emits exactly one machine-readable
`NATIVE_WORKFLOW_RESULT` after its measured work and final log checks. A lane
is complete only when all four fields are `passed`; explicit `failed`,
`not_tested`, and `not_supported` values keep diagnostic boundaries honest.
The wide matrix fails specialized adapters that omit or weaken that result.
`--allow-wire-only` is available for diagnostic runs, but it is not a
release-quality result.

Direct manipulation must be real rather than nominal. The chess browser lane
requires 64 visible board squares, a visible piece, a visibly marked legal
destination, click-to-move, an ordinary opponent chooser, and a streamed
authoritative board update. A source-square field, destination-square field,
SAN/FEN field, or generic message composer cannot substitute for those tasks.
Apply the same standard to maps, calendars, shelves, media players, galleries,
project boards, and offer/request actions: the test must operate the interface
people normally use for that object type.

The `forgefed` lane remains a monitored Forgejo incompatibility. It runs the
supported stock Forgejo release, proves its software-name allowlist rejection,
and emits an explicitly failed native result rather than spoofing NodeInfo.
WebFinger, NodeInfo, and repository actor routes alone do not prove a usable
project or issue workflow.

The separate `vervis` lane runs the official stock Vervis release. Against an
initialized stock tracker it proves resource discovery, the visible File issue
workflow, a causal authenticated stream update, the singular Ticket Offer,
matching Accept.result, incremented native Vervis ticket state, and the
authoritative accepted ticket in both browser interfaces. A clean Vervis 0.1
peer currently verifies a new Person without publishing the Create-self record
that its own Factory grant requires. The lane reports that measured stock
Vervis is part of the default 52-lane selection. Stock Vervis 0.1 currently
blocks the native tracker workflow because provisioning does not create its
required `Create-self` actor record. Keep that lane in the default denominator
and report it as blocked or unqualified, never as a pass or as an opt-in lane.
Forgejo's lane likewise remains failed until its unmodified stock peer accepts
the full repository and issue lifecycle.

The Bonfire ValueFlows lane requires an EconomicEvent to exist natively on
Bonfire, retain its ValueFlows fields in Unfathomably, survive an authoritative
update, and accept a browser-authored discussion linked to the same event.
Record the native EconomicEvent Delete result separately from ordinary Note
deletion. The pinned Cooperation build uses the official
`bonfire_api_graphql` and `bonfire_valueflows_api_schema` extensions at the
revisions in its lockfile.

The reverse workflow publishes an offer through the ordinary browser editor.
Stock Bonfire must retain one native `Proposal`, one linking `ProposedIntent`,
and one provider-owned `Intent` with the expected canonical fragment IDs.
Check that Update changes the original Intent and Delete retires the original
records. A shared Intent must remain on the other Proposal. For the private
response to a Bonfire offer, verify the native Intent type, organizer and
unrelated-user boundaries, and exact deletion of the original record.

Stock Coordination rc.9 timed out importing the mixed-attribution Group.
The scalar control imported, and the reverse global Group discovery, Follow
and Undo passed. A clean boot also reproduced migration `20261113000003`
failing on the missing `bonfire_data_time_span` table. The migration rolled
back before creating `vf_event_view` and the other ValueFlows views. The
running stock receiver routed the mixed private Create to `Bonfire.Posts`
and had no matching native Proposal Update handler.
[Bonfire rc.9](https://github.com/bonfire-networks/bonfire-app/releases/tag/v1.1.0-rc.9)
[ValueFlows migration](https://github.com/bonfire-networks/bonfire_valueflows/blob/2f3d040dfe301690d4afc07360d8cc63b3bb6285/priv/repo/migrations/20261113000003_move_vf_time_spans_to_mixin.exs)

The patched rc.8 controls passed mixed Group Follow and Undo, private native
Intent creation and deletion, and signed Proposal Update and Delete. These
results verify the peer changes in the isolated fixture. Keep the stock row
open until the published peer passes the required checks.

`python3 build_scripts/unfathomably-pinned-mix-lock-test.py`

Protects the reproducible Bonfire extension bootstrap. Missing, ambiguous, or
conflicting lockfile revisions fail instead of silently testing a moving
branch.

`mix strict`

Runs the normal backend hard gate: warning-clean compile, formatter check,
strict Credo checks, and the full test suite.

`mix test.federation`

Runs the fast federation compatibility lane. It covers platform-family
classification, source item normalization, and local group creation.

`build_scripts/unfathomably-wide-federation-smoke.sh`

Runs the broad compatibility lane across 46 selectable disposable peer
adapters. The default local list is a 31-peer high-signal set that now includes
stock Hollo/Fedify, Ghost, Loops, Takahe, Smithereen, and ActivityRelay
alongside the established social, group, event, media,
publishing, marketplace, and native-object peers. Set
`FEDERATION_WIDE_LOCAL_PLATFORMS` or use `--local-platforms` to select any
combination from the complete set. The runner builds the checked-in
`unfathomably-elixir-smoke:otp29` image automatically before local peers run,
so a separate unpublished image-preparation step is not required. A custom
prebuilt image can still be selected with `UNFATHOMABLY_SMOKE_IMAGE` or
`SMOKE_IMAGE`.

`build_scripts/unfathomably-smithereen-smoke.sh`

Runs a digest-pinned stock Smithereen 1.0.3 server against a disposable
Unfathomably instance. The lane proves actor wall, album, board, and collection
discovery; person follow/unfollow; public Group membership/unmembership; Group
wall create, edit, reply, like, unlike, and delete; native PhotoAlbum create,
edit, and delete; TopicCreationRequest delivery to exactly one cached remote
Group; authoritative BoardTopic return; board reply and reply-delete behavior;
TopicRenameRequest; and first-comment topic deletion.

Smithereen 1.0.3 caches a newly created topic before writing its
`first_comment_id`, and TopicRenameRequest similarly caches an incomplete
native topic. Immediate first-comment deletion can therefore remove the comment,
return HTTP 500, and leave an orphaned topic until the peer cache is rebuilt.
The lane recreates only the stock application container while preserving its
MySQL rows before proving the normal Delete contract, and tests rename on an
independent topic. This is reported as a stock limitation rather than hidden as
federation noise. Stock Smithereen also does not support remote Group managers,
remote creation of Group photo albums, or remote board close/pin moderation;
those operations are not claimed as Unfathomably failures.

`build_scripts/unfathomably-activityrelay-smoke.sh`

Builds stock ActivityRelay at commit
`f11d57580f2c18517d646407e6e30990ad419c8f` and proves Follow, Accept, relay
follow-back, subscriber registration, one-time public Create fanout through the
relay Announce path, verbatim public Update/Delete forwarding, followers-only
post exclusion, and Undo-based subscription and publisher cleanup. Private
activities and interaction verbs are deliberately outside relay amplification.

`build_scripts/unfathomably-hollo-smoke.sh`

Runs the official stock Hollo image against a disposable Unfathomably instance
through Hollo's supported setup, account, and OAuth flows. It covers discovery,
follows, posts, replies, favourites, unfavourites, deletes, unfollows, and Group
actor behavior in both supported directions while exercising Fedify's modern
signature, integrity-proof, collection, and visibility stack.

`build_scripts/unfathomably-ghost-smoke.sh`

Runs stock Ghost 6 with its official ActivityPub service, migration image, and
MySQL topology. It uses Ghost's normal owner setup, publication API, and signed
identity-token API to cover Articles, native Notes, bidirectional follows,
replies, likes, reposts, deletes, and Unfathomably Group participation. Public
Explore, IndexNow, and update calls are disabled for the disposable peer.
The browser-driven Article lane also proves local owner editing, exact source
recovery, identity preservation, and no-reload streaming. Ghost ActivityPub
1.2.8's actor-only inbound `Update` handler is reported as an explicit stock
limitation for remote Article revisions. Concurrent signed Create and Delete
redelivery must converge on one stock Article row, proving retry idempotence and
terminal deletion without claiming unsupported remote edit concurrency.

`build_scripts/unfathomably-loops-smoke.sh`

Builds the pinned official Loops source when necessary and runs its normal
MySQL, Redis, MinIO, Horizon, and HTTPS topology on an isolated public-looking
Docker subnet. The lane covers bidirectional account follows, native MP4 video
posts, comments, nested replies, likes, unlikes, repost delivery, deletes, and
unfollow cleanup. It verifies asynchronous state in both databases and reports
the current stock limitations: native repost routes refer to controller methods
that do not exist, and a remote nested reply on an imported remote video is
stored as a top-level Loops comment instead of a reply.

`build_scripts/unfathomably-takahe-smoke.sh`

Builds the pinned final official Takahe source revision and runs its normal
PostgreSQL, stator, shared-media, and verified-HTTPS topology. The lane covers
Person and Group discovery and follows, top-level group mention posting,
posts, replies, images, favourites, boosts, edits, polls, votes, deletes, and
unfollows in both directions. Takahe returns a pre-worker relationship snapshot
from follow endpoints, so the shared matrix waits for its bounded stator state
transition rather than misclassifying queued work as unsupported. The lane also
records that stock Takahe advertises follower and following collection URLs but
returns HTML for them even when ActivityPub JSON is requested.

Each peer records its supported and explicitly unsupported behavior in the
same capability matrix. Public-target checks can prove local discovery,
follow, hydration, like/unlike, optional reply/delete, and follow cleanup;
reverse-direction group follow, remote posting, remote comments, remote
reactions, remote deletes, moderation, and modlog checks must either pass
through a local peer adapter or be recorded as unsupported/not_tested.

`build_scripts/unfathomably-federation-safety-smoke.sh`

Runs the shared moderation and defederation safety contract before the expensive
platform matrix. This lane proves that known local defederation policy is
visible through `/api/v1/federation/status`, that account and source follows
return a clear policy reason instead of a generic failure, that local group
bans expose `blocked_by`, `can_follow`, `can_post`, and a moderation message to
clients, that local group bans federate an ActivityPub `Block`, and that the
frontend renders disabled blocked/federation controls for groups and feeds.
The peer-specific Docker lanes still prove platform behavior; this shared lane
keeps the safety UX contract consistent across all of them.

`build_scripts/unfathomably-nostr-smoke.sh`

Verifies the isolated native-Nostr fixture after its lifecycle driver has run.
The fixture intentionally contains exactly two containers: one
Unfathomably instance and one stock NIP-29 relay. PostgreSQL runs on the smoke
host so the database is not a third protocol peer. The verifier checks NIP-11,
NIP-29 metadata and content, ActivityPub-to-Nostr and Nostr-to-ActivityPub
mappings, joins, leaves, reactions, deletes, durable Undo references, corrected
NIP-01 replacement keys, and an idle terminal Nostr Oban queue.

`build_scripts/unfathomably-nodebb-smoke.sh`

Runs a local stock NodeBB peer against disposable Unfathomably instances. The
lane proves the supported category actor path, including Unfathomably follow,
NodeBB topic delivery, local like/unlike, local reply, reply delete, local
NodeBB cleanup, and unfollow. It records stock NodeBB limitations instead of
patching them: NodeBB categories do not follow ActivityPub `Group` actors,
remote Unfathomably group posts are redirected to their origin rather than
imported as local NodeBB posts, and NodeBB API-driven deletes do not federate
remote deletes in the smoke path.

`build_scripts/unfathomably-peertube-smoke.sh`

Runs a local stock PeerTube peer against a disposable HTTPS-advertised
Unfathomably instance. The lane follows PeerTube's native channel/video model:
PeerTube channels are ActivityPub `Group` actors, uploaded videos are resolved
by Unfathomably, likes/unlikes and dislikes/undislikes federate back to
PeerTube, comments federate in both directions, comment deletes are cleaned up,
and PeerTube video deletes are observed by Unfathomably. Stock PeerTube keeps a
local user's rate on a local video in its aggregate video rate collection and
broadcasts a `Video` update rather than an individual `Dislike` or
`Undo Dislike`. The harness records that reverse per-user limitation, along
with non-video text group-post import, rather than patching PeerTube.

For private nested-Docker QA, set `UNFATHOMABLY_SMOKE_NESTED_MEDIA=1` on the
lane invocation when the parent Docker profile prevents decoder namespaces.
Only the disposable BE container receives `seccomp=unconfined`,
`apparmor=unconfined`, and `systempaths=unconfined`; no `SYS_ADMIN` capability
or privileged-container mode is added. A real `media_sandbox.py`/`ffprobe`
preflight must succeed before the stack starts. Upload filters and the inner
decoder's file, process, credential, and network restrictions remain enabled.
This is a private QA opt-in, not a production deployment recipe. Federation
TLS verification uses the generated smoke CA rather than an insecure adapter.

`build_scripts/unfathomably-friendica-smoke.sh`

Runs a local stock Friendica peer against a disposable Unfathomably instance.
The lane uses dotted internal hostnames so Friendica resolves the
Unfathomably group by ActivityPub handle instead of falling back to the Atom
feed advertised on HTML profile pages. It creates a Friendica author and forum
account, follows groups in both directions, and exercises posts, replies,
likes, unlikes, deletes, and unfollow cleanup across the boundary. The harness
records stock Friendica limitations instead of patching Friendica: favourites
of remote forum copies are local-only, and Friendica stores group-targeted
remote posts as forum-owned copies that are not removed by the remote author's
Delete.

`build_scripts/unfathomably-hubzilla-smoke.sh`

Runs a local stock Hubzilla peer against a disposable Unfathomably instance.
The lane installs Hubzilla with `pubcrawl`, creates a normal author channel and
a forum-style `Group` channel, follows groups in both supported directions, and
exercises Hubzilla-to-Unfathomably group posting,
Unfathomably-to-Hubzilla group posting, local reactions, local cleanup, and
delete delivery. The harness records stock Hubzilla limitations instead of
patching Hubzilla: remote replies under Hubzilla-authored content are accepted
but not materialized in the smoke-observable item table, Hubzilla's stock
`item/update` API returns `invalid post id` when replying to imported
Unfathomably ActivityPub objects, Hubzilla likes of imported Unfathomably
content do not federate back during the smoke window, remote Deletes are
accepted but do not mark imported Unfathomably rows deleted, and no stock
CLI/API unfollow helper was available for the reverse Hubzilla connection.

`build_scripts/unfathomably-gotosocial-smoke.sh`

Runs a local stock GoToSocial peer against a disposable Unfathomably instance.
The lane follows GoToSocial's native account-style federation model: accounts
resolve and follow in both directions, posts and replies flow both ways,
likes/unlikes are observed by the origin server, top-level deletes are checked
from both sides, and unfollow cleanup runs at the end. The harness also probes
whether stock GoToSocial can import an Unfathomably `Group` actor as a
followable account. If it cannot, the result is recorded as an explicit stock
limitation instead of being confused with untested group coverage.

`build_scripts/unfathomably-flohmarkt-smoke.sh`

Runs an official stock Flohmarkt marketplace peer against a disposable,
HTTPS-advertised Unfathomably instance. The lane covers Flohmarkt's native
listing, listing update, deletion, conversation, report, and instance-follow
behavior. It also covers Unfathomably's marketplace connector contract: an
administrator configures one explicit remote instance actor, the local
`/users/instance` service actor sends a normal ActivityPub `Follow`, authors
can see only aggregate delivery readiness, and a public offer must explicitly
opt in before it can be distributed. No marketplace is crawled, backfilled, or
contacted outside the disposable test network.

Flohmarkt's instance actor can retain an incoming service-actor Follow as
pending when it does not dispatch an ActivityPub `Accept`. That is reported as
a stock limitation, not a test failure and not permission to deliver offers.
Unfathomably delivers only after an accepted relationship, and connector
removal sends an `Undo` before deleting the local allowlist policy.

`build_scripts/unfathomably-misskey-smoke.sh`

Runs a local stock Misskey peer against a disposable Unfathomably instance. The
lane follows Misskey's native account-and-note model: accounts resolve and
follow in both directions, notes and replies flow both ways, favourites,
emoji reactions, unreactions, top-level deletes, and unfollow cleanup are
checked from both sides. It also covers Misskey-specific federation behavior:
`_misskey_summary` profile text imports, `_misskey_reaction` emoji reactions,
and `_misskey_quote` / `quoteUrl` quote notes must surface through the
Unfathomably API fields consumed by the frontend. Stock Misskey does not expose
forum-style ActivityPub `Group` actor behavior, so that family is recorded as
not supported rather than treated as a failed group lane.

`build_scripts/unfathomably-pixelfed-smoke.sh`

Runs a local stock Pixelfed peer built from the official Pixelfed source
Dockerfile against a disposable Unfathomably instance. The lane follows
Pixelfed's photo-oriented account model: accounts resolve and follow in both
directions, image posts flow both ways, remote media attachments remain visible
through each Mastodon-compatible API, replies flow both ways, favourites are
observed by the origin server, local unfavourite cleanup is checked,
Pixelfed-origin deletes are observed by Unfathomably, and unfollow cleanup runs
at the end. Stock Pixelfed may accept remote Undo Like and Delete inbox
deliveries without decrementing the remote status favourite counter or hiding
imported Unfathomably statuses, so those edges are recorded as explicit
capability probes instead of being treated as silent coverage. The harness also
probes whether stock Pixelfed can import an Unfathomably `Group` actor as a
followable account and records the result explicitly.

`build_scripts/unfathomably-funkwhale-smoke.sh`

Runs a local stock Funkwhale peer against a disposable HTTPS-advertised
Unfathomably instance. The lane follows Funkwhale's native music model:
Funkwhale boots with PostgreSQL, Redis, Celery, and a protected-media nginx
proxy, publishes a public library and tagged audio upload, and Unfathomably
resolves the resulting ActivityPub audio object. Favourites and unfavourites
are checked locally and as outbound Funkwhale inbox deliveries, while stock
Funkwhale remote `TrackFavorite` materialization is reported explicitly as a
capability probe. Funkwhale audio delete behavior is likewise reported as a
capability probe because stock upload deletion can leave the ActivityPub track
object visible. Funkwhale's stock behavior around generic account follows and
forum-style `Group` actors is reported explicitly instead of being treated as
silent group coverage.

The local-origination side uses the ordinary Worlds controls rather than wire
notation. A browser creates and selects a named music library, uploads and
describes a track, and publishes it. Stock Funkwhale must fetch and follow the
Library through its own API, persist the resulting Audio as real Upload/Track
application state, and remove playable state after the local author deletes it.
The lane cannot report local origination success from inbox delivery alone.

## What this is meant to catch

The first compatibility target is shape drift. A remote service can change
NodeInfo, actor metadata, or ActivityPub object payloads without warning. The
tests should fail close to the normalization layer instead of later in a
frontend screen.

The second compatibility target is semantic drift. Groups, sources, long-form
articles, audio, video, events, photos, books, and bookmarks all need different
native-feeling UI affordances. Backend tests should keep those families stable.

The third target is release drift. The strict lane must stay warning-clean
because long-lived federation code gets painful when compiler and linter output
is treated as harmless background noise.

## Inspired practices

* Mastodon splits backend tests, frontend tests, linting, browser tests, and
  optional search integration so expensive services do not block fast feedback.
* Lemmy and Misskey both keep explicit federation test lanes that exercise
  multi-instance behavior.
* GoToSocial uses a testrig mindset, where local, disposable instances make
  integration work less spooky.
* PeerTube runs service-backed test matrices and uploads logs on failure.
* Pixelfed keeps a simple framework-native lane that is easy for contributors
  to run.

## Next layers

The current fast lane should be extended with fixture payloads captured from
the platform families we care about most:

* audio: Funkwhale
* longform: WordPress, WriteFreely
* microblog: snac, Misskey, Sharkey, Iceshrimp, Mitra, wafrn
* photo: Pixelfed
* video: PeerTube, Owncast
* books: BookWyrm
* bookmarks: Postmarks
* groups: Lemmy, Lotide, Mbin, PieFed, FediGroups, Discourse, NodeBB
* events: Mobilizon, Gancio
* generic: Bonfire, Friendica, Hubzilla

## Discourse ActivityPub bidirectional smoke lane

Use `build_scripts/unfathomably-discourse-smoke.sh` when checking Discourse
category actors against Unfathomably groups. The harness uses the stock
`discourse/discourse_dev:release` image and clones the official
`discourse-activity-pub` plugin into a throwaway source checkout, so failures
should be treated as either harness assumptions or Unfathomably compatibility
issues rather than fixed by patching Discourse.

The intended coverage is broad, matching the Lemmy, PieFed, MBin, PeerTube, and
NodeBB lanes where the peer platform exposes the needed capability:

- Unfathomably follows a Discourse category `Group` actor.
- The Discourse category actor follows the Unfathomably group and posting user.
- Discourse creates a category topic that Unfathomably resolves and renders.
- Unfathomably likes, unlikes, replies to, and deletes a reply under the Discourse topic.
- Unfathomably creates a group post that Discourse imports into the category.
- Discourse replies to, likes, and unlikes under the Unfathomably post.
- Unfathomably-origin reply and post deletes propagate into Discourse.
- Discourse-origin deletes are capability checked. The current stock plugin path
  can generate non-deliverable Delete activities for deleted posts, so the
  harness records that direction as `not_supported` instead of pretending it
  passed.
- Both sides unfollow at cleanup.

Example remote run on the `.99` smoke host:

```sh
docker rm -f uf-discourse-330a-discourse-proxy uf-discourse-330a-discourse \
  uf-discourse-330a-be-proxy uf-discourse-330a-be \
  uf-discourse-330a-be-a uf-discourse-330a-be-b uf-discourse-330a-be-db >/dev/null 2>&1 || true
docker network rm uf-discourse-330a-net >/dev/null 2>&1 || true
cd "$HOME/unfathomably-smoke/work/pleroma"
SMOKE_PREFIX=uf-discourse-330a SMOKE_POLL_ATTEMPTS=120 \
  bash build_scripts/unfathomably-discourse-smoke.sh
```

## Native Nostr and NIP-29 lane

Unfathomably remains ActivityPub-authoritative. Local users and groups keep
their existing ActivityPub identities, moderation, storage, and timelines.
The Nostr bridge signs projections of those records and imports approved relay
events into ordinary ActivityPub users, groups, activities, and objects. It
does not turn Unfathomably into a Nostr-primary server and never imports a
remote user's private key.

The `.99` fixture uses:

- `unfathomably-nostr-smoke`, exposing the application and its bounded local
  relay on port 45000.
- `unfathomably-nip29-relay`, a stock NIP-29 group relay on port 43000.
- Host PostgreSQL on port 55432, outside the protocol-container count.

Run the post-lifecycle verifier on the smoke host:

```sh
cd "${NOSTR_SMOKE_WORKTREE:?Set the path to the smoke checkout}"
NOSTR_GROUP_ID=04b568 \
NOSTR_OWNER_PUBKEY="${NOSTR_OWNER_PUBKEY:?Set the smoke actor public key}" \
bash build_scripts/unfathomably-nostr-smoke.sh
```

The tested lifecycle covers:

- resolving native `npub` and `nprofile` identities into followable local
  account projections;
- discovering NIP-29 `naddr` communities and following or leaving them through
  the normal group workflow;
- importing native group roots, compact group replies, reactions, reposts,
  deletes, joins, and leaves;
- exporting local group roots, replies, reactions, reaction Undo, deletes,
  joins, and leaves to the group relay;
- publishing local groups as NIP-29 metadata and accepting native members,
  posts, replies, reactions, deletes, and leave events;
- replacing NIP-02 contact lists after profile follow and unfollow;
- rejecting unsolicited unknown writers at the local relay, invalid
  signatures, unauthorized group writes, oversized messages, unbounded
  filters, and per-connection event floods.

The stock group relay is deliberately specialized: it accepts NIP-29 group
traffic but rejects general profile metadata and contact-list kinds. That is a
relay policy result, not permission to weaken Unfathomably's local writer
boundary. General profile events are synchronized only through separately
approved general-purpose relays, while NIP-29 events go to each group's
authoritative relay.

The public `/relay` path must preserve WebSocket upgrades at the reverse proxy.
For nginx, use a dedicated exact location rather than allowing the request to
fall through to an ordinary HTTP proxy:

```nginx
location = /relay {
    proxy_pass http://pleroma_backend;

    proxy_cache off;
    proxy_buffering off;
    proxy_request_buffering off;

    proxy_read_timeout 86400s;
    proxy_send_timeout 86400s;

    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_set_header Sec-WebSocket-Protocol $http_sec_websocket_protocol;
}
```

An ordinary request with `Accept: application/nostr+json` still reaches NIP-11
through this location because `$connection_upgrade` is empty unless the client
requests a WebSocket upgrade.

Mostr follow migration is dry-run-first:

```sh
mix pleroma.nostr migrate_mostr --relay wss://approved-relay.example
mix pleroma.nostr migrate_mostr --relay wss://approved-relay.example --execute
```

The dry run only decodes and reports candidates. Execution resolves the native
identity, establishes the native follow first, and unfollows the Mostr actor
only after that succeeds. Existing Mostr actors and historical activities are
retained so old links and conversations do not break. Candidate discovery is
bounded to Mostr-hosted actors with local followers; it does not resolve every
historical Mostr actor cached in the users table.

## 3.9.0 release disposition

The 52-case release matrix has 50 accepted cases and two documented upstream
limitations. The count comes from the accumulated qualification of this cohort.
It does not include the separate 206-candidate historical audit.

| Peer and tested release | Stock result | Patched control |
| --- | --- | --- |
| Bonfire `v1.1.0-rc.9` (`sha256:6bd053309e3eb1b0f28af17bd69abf5044030abd67353a1d1ff50e26f035565d`) | The TimeSpan migration rolls back before creating `vf_event_view`. The stock mixed private Create and native Proposal Update checks also remain unqualified. | Mixed Group Follow/Undo, private Intent Create/Delete, and signed Proposal Update/Delete passed in the isolated patched receiver. |
| MBin `1.11.1` (`sha256:ca2df3cdf09b646f724072cca7e52d05383fc42ef7285dd1ae5a12913897b600`) | A copied reply stayed visible after MBin relayed the Delete over public HTTPS. The independent subscriber stored the matching Tombstone. | The patched peer physically removed both tested reply types, kept parent counts coherent, and passed the independent subscriber checks. |

The 3.9.0 release accepts these two limitations. The stock smoke tests
continue to require full released-peer behavior. Retest each limitation when
an official build contains the relevant fix. See the
[Bonfire release](https://github.com/bonfire-networks/bonfire-app/releases/tag/v1.1.0-rc.9)
and the [MBin stock findings](docs/FEDERATION_MBIN_STOCK_FINDINGS.md).

## Remaining broad-platform full-matrix boundaries

### Wafrn

The stock Wafrn backend's signed actor fetch uses a public-unicast DNS lookup.
In the November 5, 2026 disposable test, its Docker bridge resolved the
Unfathomably actor to a private `172.20.x.x` address. Wafrn completed its
actor-lookup jobs without fetching that actor, and the Follow did not become
accepted in Wafrn. A direct HTTPS fetch with the smoke CA succeeded, so the
observed boundary is the peer's SSRF policy, not DNS or TLS. Keep this lane
unqualified until a controlled, publicly routable QA endpoint is available.
Do not disable Wafrn's SSRF guard or borrow an unrelated public address block
for the test network.

### MBin fixture integrity

The MBin fixture must not repair the peer's persistence, deletion or notification
logic to obtain a passing result. See the [stock-behavior findings](docs/FEDERATION_MBIN_STOCK_FINDINGS.md)
for the currently open remote-comment Delete failure, observed controls and
unresolved Like/Undo refetch signal. Diagnostic continuations are not complete
lane passes.

### FediGroups

`build_scripts/unfathomably-wide-federation-smoke.sh` treats FediGroups as a
public group-relay target rather than a Lemmy/PieFed/MBin-style local peer.
Stock FediGroup can advertise groups and boost posts that mention a group, but
upstream currently documents several operations as not implemented: web UI
posting, like/share actions, Delete activities, edit activities, group pages,
group editing/deletion, and moderation.

Because of that stock platform shape, the wide matrix records FediGroups
Delete, reaction, threaded-comment, arbitrary remote-group-follow, and
moderation checks as `unsupported` rather than as passed or silently skipped.
The remaining useful FediGroups harness work is narrower: boot a disposable
stock FediGroup instance, create a test group through its supported setup path,
and prove Unfathomably-to-FediGroup group mentions are accepted and reboosted.

### MBin stock HTTPS fixture

The MBin lane uses a digest-pinned, unmodified official image. Set distinct
`SMOKE_A_ORIGIN`, `SMOKE_B_ORIGIN` and `MBIN_ORIGIN` HTTPS origins on port 443,
with real public DNS and trusted certificates. Keep `SMOKE_A_HOST`,
`SMOKE_B_HOST` and `MBIN_PROXY_ALIAS` as separate private Docker aliases.
Publish the three services through the explicit RFC1918 `SMOKE_BIND_ADDRESS`;
the peer HTTP listener is private ingress behind the managed TLS gateway.
`MBIN_SMOKE_VALIDATE_ORIGINS=1` validates syntax without creating services or
work directories. Preload `MBIN_IMAGE` by official digest; this lane neither
builds a modified peer nor rewrites signatures, discovery, DTOs or fetch policy.
Actor discovery uses MBin's normal search API. Mercure compatibility uses its
native environment setting. Earlier patched-peer results are diagnostic only,
not qualification evidence for this clean fixture.

Use the current `/api/search/v2` actor resolver, not the deprecated URL import
path. Set `MBIN_TRUSTED_PROXIES` to the actual managed ingress addresses or
subnets. The fixture provisions push keys with MBin's native idempotent command
before creating users, and checks the messenger's queue rather than Caddy.
The clean run on 2026-11-07 passed discovery and both follows, but remains failed:
MBin's native Delete handler left a remote comment visible after a Doctrine
`Activity#objectPostComment` cascade-persistence error. No peer source or vendor
files changed. The observed reaction refetches use MBin's instance actor, not a
named recipient of the private Undo; the Like row is gone after retraction.
Keep recipient-scoped fetch authorization: a shared host is not delegation.
The peer must use an authorized recipient or its validated received activity.
This diagnosis does not resolve comment Delete or make the lane pass. The
published `v1.11.0` amd64 image resolves to the same tested digest, so pulling
that tag again does not provide different peer code.

### PieFed stock HTTPS fixture and restarts

The stock local lane requires three real public HTTPS origins and a verified,
pinned upstream source archive. Its `stock-https-v1` image compiles the upstream
Dockerfile without source changes; the old `private-http-v2` rewrite image is
not stock-peer qualification. Keep public actor names separate from Docker
aliases and use the explicit LAN binding for the independently managed gateway.
See `build_scripts/README-public-origin-qa.md` for origin-only preflight and
gateway requirements. A successful preflight is not a full matrix pass.

The stock `flask init-db` command drops application tables and rotates actor
keys. The maintained terminal helper first inspects the native Site and local
administrator models. It reuses only the expected verified administrator,
credentials, role and keys, and refuses a populated database that does not
match the owned fixture. An empty migrated database still takes the ordinary
stock initialization path. Never bypass this guard to restart a retained peer.

Restart qualification must compare native key fingerprints and row counts,
not just HTTP readiness. A fixture already reset by the old startup command
must be recreated for the full federation lane; restoring a green health check
does not restore its former communities, relationships or activity evidence.

For group-wrapped votes, a missing individual activity may be confirmed only
by fetching the canonical Announce from the voter's own origin and matching
the wrapper actor, activity identity, type, author and target. A Group's signed
inline assertion alone is insufficient. Other-origin voters and temporary or
authentication failures do not use this recovery path.

### Hubzilla

Hubzilla now has a stock local Docker harness:
`build_scripts/unfathomably-hubzilla-smoke.sh`. It is the authoritative
full-matrix lane for Hubzilla behavior that can be driven through stock
Hubzilla setup, channel, ActivityPub, and API surfaces. The public-target lane
remains useful for broad discovery checks, but reverse actions should be judged
from the local harness because they require authenticated Hubzilla channels.

The current stock limitation set is explicit: Hubzilla accepts some remote
inbox deliveries without exposing matching item-table state, and the stock
authenticated API cannot drive every browser-visible operation for imported
ActivityPub content. Those cases are reported as `not_supported`, not as
Unfathomably failures.

Do not infer forum publication from a successful inbox response. The pinned
stock 11.4.2 fixture currently blocks the mandatory public forum-root workflow:
its `tgroup_check()` checks the plural `terms` field but reads singular `term`.
Unfathomably now emits a canonical Group Mention for an explicitly addressed
opening post, without promoting replies or cc-only recipients into mentions.
The stock receiver persists that tag, the public audience, and the direct
forum recipient, but stores the post only for its system channel, not the
forum. A read-only diagnosis against that actual received item reproduces the
admission failure; supplying the alias only in the diagnostic's memory makes
the stock function accept it. This is evidence of the peer defect, not a peer
patch, alternate wire format, or passing forum test. Keep this lane unaccepted
until its mandatory public forum workflow passes on an unmodified stock peer.

## Peer-specific feature audit

This table is the selection record for the stock peers in the automated smoke
matrix. A feature is promoted into Unfathomably only when it has a useful
client-facing meaning outside the originating server. Stock limitations remain
explicit adapter results rather than being hidden as generic success.

| Peer | Distinctive federation surface | Acceptance decision |
| --- | --- | --- |
| Discourse | Category actors, topics, and category-targeted replies | Keep the category/topic model in the adapter. Unfathomably renders the category as a group and tests topics, replies, reactions, deletes, and follow cleanup in both supported directions. |
| FediGroups | Hashtag-driven group bot that announces matching posts | Keep bot-specific commands in the adapter. Test group discovery, mention/hashtag announcement, follow cleanup, and every upstream unsupported operation explicitly. |
| Friendica | Forum actors plus native `Dislike` and `Undo Dislike` | Promote dislikes to a first-class status action. Test counts, attribution, undo, forum posts, replies, deletes, and follows in both directions. |
| Funkwhale | `Library`, `Track`, `Audio`, `Listen`, and track favorites | Promote federated Track listens through the existing scrobble API and native audio source-item UI. Test real Track listens in both directions, plus audio rendering and favorite probes. |
| Gancio | Event-first federation with `Place` location data | Preserve Event and Place metadata in the shared event UI. Test event creation, location rendering, comments, deletes, and moderation boundaries. |
| GoToSocial | Strict account-oriented ActivityPub and conservative object validation | Use it as the strict microblog compatibility lane. Its behavior does not require a separate product feature; test ordinary lifecycle and safe Group rejection. |
| Hubzilla | Nomadic identities, channel aliases, and forum channels | Preserve aliases and forum attribution. Keep channel-management quirks in the adapter while testing the supported group lifecycle. |
| Iceshrimp.NET | Misskey-family quote and emoji-reaction extensions | Reuse the quote and emoji-reaction UI. Test `_misskey_quote`, profile summary, reaction, undo, and ordinary lifecycle; do not expose server-specific client APIs. |
| Lemmy | Community actors, threaded posts/comments, upvotes, and downvotes | Promote native downvotes as status dislikes. Test group lifecycle, comments, deletes, votes, downvotes, and undo in both directions. |
| Mastodon | De facto Mastodon API, `Question` polls, and poll votes | Retain the existing poll composer/results UI. Test poll rendering and actual remote votes in both directions in addition to the account/status baseline. |
| MBin | Magazines, article threads, boosts/favorites, and native article downvotes | Promote downvotes through status dislikes, respecting MBin's deliberate ban on post downvotes. Test Unfathomably `Dislike` and `Undo Dislike` on MBin article comments. Record that stock MBin stores its own article-comment downvotes locally but does not federate `Dislike` or `Undo Dislike` to the remote author. |
| Misskey | `_misskey_summary`, `_misskey_reaction`, `_misskey_quote`, and polls | Reuse profile summary, emoji reaction, quote, and poll UI. Test all four surfaces and poll votes in both directions. |
| Mitra | Subscription/payment metadata layered onto microblog ActivityPub | Keep payment and chain-specific state out of the generic status model until a stable portable consumer exists. Test profiles, posts, reactions, moderation, and lifecycle without inventing wallet UX. |
| Mobilizon | Groups, Events, Places, event comments, and RSVP `Join`/`Leave` | Reuse the existing event card and RSVP controls. Test Join, Accept, Leave, event comments, deletes, group follows, and reports across the boundary. |
| NodeBB | Forum category actors, topics, and NodeBB profile fields | Treat categories as groups and topics as threaded status roots. Keep NodeBB-only administration outside the product UI. |
| Owncast | Stock 0.3 `Service` actors, live-stream lifecycle/preview metadata, and featured-stream `Offer`/`Leave` signals | Render a native live-stream preview and retain Service actor identity. Test the current stock 0.3.0 featured-stream endpoint and assert its Owncast-only target restriction, while reporting that Unfathomably cannot originate an Owncast broadcast without an RTMP ingest service. Owncast's directory protocol is opt-in and can deliver lifecycle pings to third-party ActivityPub directories, but Unfathomably does not currently request directory follows. Treat transient `Offer`, `View`, and `Leave` receipts as lifecycle signals, not posts. |
| PeerTube | Channel groups, `Video`, comments, and video `Dislike` | Reuse media cards and status dislikes. Test Unfathomably `Dislike`/`Undo Dislike`, comments, comment deletes, video delete, and channel follow behavior. Stock PeerTube exposes local-user rates on local videos through aggregate ActivityPub collections and broadcasts a `Video` update rather than sending an individual `Dislike`/`Undo Dislike`, so the reverse per-user action is explicitly unsupported. |
| PieFed | Community actors, threaded content, and signed vote activities | Promote native downvotes as status dislikes. Test group posts, comments, deletes, votes, downvotes, and undo in both directions. The unmodified HTTPS run at revision `9c1da22995365231155011a9b33ae8d5979f103e` passed both `Undo Dislike` directions, including vote-row removal and aggregate counts. The current matrix parser accepted all eight capability checks with native requirements enabled; PieFed is not a specialized-browser-gated lane. Earlier zero-effect/stale-counter reports from the private-HTTP fixture did not reproduce and are not confirmed limitations of this clean stock run. |
| Pixelfed | Photo-first posts and media-centric profiles | Reuse the attachment/gallery UI and verify real image attachment federation in both directions. Keep Pixelfed collections outside scope until they have portable wire semantics. |
| Postmarks | Bookmark-oriented ActivityPub objects and collections | Preserve bookmark source metadata and render bookmark cards. Test bookmark creation, hydration, deletion, and supported follow/moderation behavior. |
| Sharkey | Misskey-compatible quotes, reactions, profile summary, and polls | Run the shared Misskey-family harness against the stock Sharkey image, including poll votes and quote/reaction cleanup. |
| snac | Small, deliberately minimal ActivityPub implementation | Use it as the minimal-protocol interoperability lane. No snac-only product feature is needed; strict ordinary lifecycle behavior is the value. |
| wafrn | Rich emoji reactions and quote-style posts in a microblog UI | Reuse the generic emoji-reaction and quote UI. Keep WAFRN-only presentation metadata in source previews unless another peer consumes it. |
| WordPress | Long-form `Article` objects, canonical links, and site authorship | Render Article source cards with canonical links and preserve long-form content. Test article discovery, comments, deletes, follows, and moderation boundaries. |
| WriteFreely | Blog `Article` objects and collection/outbox feeds | Reuse Article/source-card UX and preserve canonical author/blog links. Test article hydration, replies, deletes, follow cleanup, and explicit unsupported actions. |

The cross-peer baseline remains bidirectional follow and unfollow where the
peer supports Person actors, group follow and group unfollow where it exposes
Group actors, post/comment creation and deletion, reaction and undo, account
blocking in both directions, moderation reports/actions, and a visible local
defederation reason. Each adapter must print `supported`, `not_supported`, or
fail; silence is never coverage.

# end of FEDERATION_TESTING.md
