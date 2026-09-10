# Worlds and Groups qualification, 2026-09-09

## Scope and workflow outcome

This pass covers all 16 families: audio, video, longform, photo, books,
bookmarks, groups, events, development, models, marketplace, games, routes,
culture, coordination, and publishing.

The workflow changes are not limited to hiding browser errors:
- Shared creators use field-first forms and task-specific actions rather than a
  second layer of explanatory cards. The fifteen non-group create routes were
  included in the browser baseline and shared creator regression coverage.
- Groups uses the native group feed, discovery, membership and creation routes.
  Route tests must unmount Worlds after a redirect, as the real app does.
- Reading discovery renders received reviews in normal status context, accepts
  untitled reviews, and applies current-object privacy and duplicate protection.
- Project discovery distinguishes repositories/projects from development
  activity. A selected project exposes its issue workflow and an honest empty
  state instead of presenting activity as a project directory.
- Marketplace discovery separates public listings, My listings and Watchlist.
  Native and verified remote listings expose price, state, location and local
  actions. Owner scope retains private and closed ads for their actual owner;
  untrusted caller-supplied actor strings cannot grant that access.
- Query state, cancellation and pagination respect account, server and scope.
  Next/previous navigation uses actual server cursors rather than guessed page
  increments.

These are improvements to the existing workflows, not a claim of full feature
parity with every remote platform. Live qualification was read-only: no posts,
follows, reviews, listings, shelf changes or messages were created.

## Repairs found during qualification

- Bounded speculative JavaScript preloads while preserving required CSS and the
  original lazy-load error. Existing sessions retain prior release chunks.
- Retired WebSocket handshakes no longer close prematurely during navigation.
  Late callbacks are invalidated, retired retries stop, and a ten-second
  deadline still bounds a genuinely stalled handshake.
- Small image bodies are checked before committing a successful HTTP response.
  Truncation and body timeouts can now use the existing uncached fallback
  instead of producing a broken HTTP/2 response. Error logging, byte/time limits,
  MIME handling, HEAD, range responses and large-file streaming remain intact.
- Added a sparse, concurrent owner-marketplace index, then corrected the query
  after production EXPLAIN proved the index alone was insufficient.
  An owner-filtered OFFSET 0 subquery prevents PostgreSQL from flattening the
  query back into a scan of every local post. Pagination is still applied after
  the same activity and ownership checks; candidates are not prematurely limited.
- Brief, signing-context-aware caching of remote raw HTTP 429 responses avoids
  repeated fetches during a rate-limit interval without caching authorization
  failures as successful results.

The owner-query module also passed strict complexity checks after its existing
listing normalization helpers were separated into focused functions. No lint
suppression or browser alarm filter was added to make qualification pass.

## Browser evidence

Every case below used a genuine 600000 ms observation period, with browser
events, WebSocket state, application logs and PostgreSQL observations retained.

| Phase | Cases | Result | Runtime identity |
| --- | --- | --- | --- |
| Full baseline, Sep 8 | 85 | 83 passed; Photo feed/search failures retained | FE 5d25fa30... |
| Combined-release affected routes | 12 | 9 passed; Photo search, bookmark creator and slow My listings failures retained | FE fb4a2b1f... |
| Final FE/image repair, Sep 9 03:18-04:21 UTC | 6 | All passed | FE 0121169a..., BE PID 186290 |
| Final owner-query deployment, 04:24-04:34 UTC | 1 | Passed | Same FE, BE PID 192500 |

The baseline contains 68 authenticated and 17 anonymous cases, including all
fifteen non-group creator routes and the native Groups routes. The six final
cases were My listings, Photo search, bookmark creation, Photo feed, Groups feed
and Notifications. Internal navigation, media and authenticated streaming were
enabled. Visible Photo/Groups posts and Notifications were observed; an empty
My listings result was consistent with the authenticated API response.

The six-case run had no browser warnings or errors. The final owner-query case
also had no browser alarms and received 24 WebSocket frames. Earlier failures
remain failures in their original reports; they were not relabeled as passes
or represented as a full 85-case run on the final artifact.

## Source qualification

- Combined discovery/fetcher backend batch: 85 tests passed.
- Combined focused frontend batch: 65 tests passed, with strict scoped ESLint,
  full TypeScript, i18n checks and a production Vite/PWA build.
- Shared creator regression batch: 118 tests passed in the preceding workflow
  qualification.
- WebSocket cleanup: 22 tests passed; a real Brave delayed-upgrade fixture
  reproduced the old warning and showed a clean HTTP 101/close with the repair.
- Image proxy: 12 new and 28 existing tests passed.
- Final owner-query module: 12 existing listing tests plus 2 real Ecto SQL-shape
  regression tests passed. Candidate compilation, formatting and strict Credo
  on the two changed source/test files passed.
- Production compilation with warnings as errors passed before each BE restart.

Counts describe individual qualification runs, not a deduplicated test total.
An earlier accidentally full-tree Credo invocation found existing baseline
diagnostics and failed. This report does not claim a clean full-tree Credo run.

## Performance and deployment

The original owner query inspected 16642 objects, used roughly 430000 shared
buffer accesses and took 5344.999 ms in the measured post-index plan. The
owner-first candidate used the sparse index, eight shared hits and 0.790 ms.
After deployment, three authenticated public-proxy API requests returned HTTP
200 in 1444, 200 and 78 ms, with scope=mine and the correct empty result.

The concurrent index completed successfully in 7489.3 seconds without a
PostgreSQL restart. Source, configured upload directory identity and file/byte
counts were checked during promotion. Both upload roots remained unchanged.

- FE artifact: 0121169a8df71be74e1e194699644921bd14b903c3b85025ea665869542ec185
- FE index: 45d9c8cc5cec5048d2e87f308de3cb2d9f2a37ed9e95aeeaa7f4d998cd38c410
- Final BE overlay: 0678d068432d66e7a010e9a3827b56f66c7b7b41407bed6e4dcc66aa0fd7ab61
- Final service start: 2026-09-09 04:23:31 UTC; PID 192500; NRestarts=0.
- All 13 changed BE files and all 34 FE build inputs matched canonical sources
  before these documentation-only completion notes were added.
- Both canonical changelogs contain their corresponding source changes.
  Documentation-only additions do not require rebuilding the unchanged FE.

Rollback backups:
- /var/backups/unfathomably/20260908T230325Z-worlds-qualified
- /var/backups/unfathomably/20260909T010951Z-worlds-streaming-cleanup
- /var/backups/unfathomably/20260909T011027Z-worlds-final-followup
- /var/backups/unfathomably/20260909T042221Z-worlds-owner-query

## Retained operational observations and limits

The inspected final intervals had no PostgreSQL journal errors, blocked queries
or long active queries in their bounded snapshots. Janitor activity continued.
That does not mean every remote request succeeded or that the system's entire
journal was warning-free.

Receiver job 96040572 completed on its second attempt after an earlier timeout.
A repeatedly failing Detroit Riot City video later returned matching 1024-byte
HTTP 206 responses from its origin and the public proxy. Damus relay HTTP 521
episodes showed bounded reconnect backoff and successful reconnection. Remote
403/429/502 responses, missing objects and timeouts remain recorded, as do
occasional slow notification/media requests. Those observations are not proof
of permanent remote availability or grounds to weaken signature validation.
The final owner-page interval contained a rejected signature/actor mismatch;
the authentication boundary was preserved.

Raw browser reports, backend intervals, source manifests and failed as well as
successful qualification output are retained with the audit evidence. Temporary
deployment extraction trees may be removed only after that evidence is archived
and the live identity has been checked.

<!-- end of WORLDS_GROUPS_QUALIFICATION_2026-09-09.md -->

