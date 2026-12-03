# Source-bound qualification

The qualification runner records completed stages against their actual source,
tests, configuration, vendored code, tool identity and prerequisite evidence.
Changing those inputs invalidates the stage. Changing a result artifact also
invalidates it. A failed prerequisite blocks its dependents, not independent
work. This is an evidence runner, not an automatic audit-row closer.

## Local infrastructure tests

```sh
node build_scripts/qualification-runner.cjs \
  --manifest build_scripts/qualification-plan.json \
  --profile infrastructure --state /an/owned/path/outside/the/source
```

The BE and FE copies of the runner are identical. Its tests use Node's built-in
test runner and add no dependencies. Receipts keep two completed generations per
stage, bounded logs and hashes of the complete output stream. There are no source,
dependency, build or database copies. Existing lock files are never silently
removed; resolve an interrupted owner explicitly before continuing.

## Real two-node component tests

`Pleroma.QualificationCluster.with_cluster/1` starts two actual BEAM VMs. Each has
its own SQL pool, caches and Phoenix PubSub instance. Both use the existing
private PostgreSQL database. Only a uniquely named fixture schema is created and
removed. The fixture does not clone or drop databases, and never starts protocol
connectors or an HTTP server.

The fixture supplies transaction barriers before SQL commit and inside a
post-commit callback, correlated PubSub waits, node loss and restart. Worker
completion is acknowledged, not inferred from a sleep or an empty queue. Peer
control uses OTP's standard-IO alternative connection, independently of the
distribution link under test. The callback's scope owns every peer handle.

The private launcher requires an existing QA source/build/dependency tree and
the complete, reconciled SHA-256 ownership manifest. On the currently verified
qualification host, run:

```sh
sudo bash build_scripts/qualification-private.sh \
  /var/tmp/unfathomably-native-qa-20261003-022 \
  /var/tmp/unfathomably-native-qa-20261003-022/COMPLETE-OWNERS.sha256 \
  SOURCE_SHA256 UNIQUE_RUN_ID ha
```

It refuses the production DB port, remote database hosts, host networking,
redirected paths and unowned upload directories. It reuses the private build,
caps schedulers, isolates networking, checks source hashes before/after, and
stops PostgreSQL and the private EPMD instance. Stdout is the complete JSON case
report; diagnostics go to stderr. The source digest must identify the complete
manifest, not just the recently edited files. Do not substitute the retired .99
host or point this launcher at `/opt/pleroma`.

The ExUnit launcher enumerates every selected test before execution. Duplicate,
missing, skipped, failed and zero-test results are rejected. Ordinary suites may
declare the existing `federated`, `erratic` and `ha_qualification` exclusions; the
HA scope permits none. Default tests exclude the opt-in real-node suite.

## Wiring application requirements

Copy the qualification plan into operator-owned state and configure argv arrays,
explicit inputs, declared report files and tool-version probes for the selected
environment. A remote command can emit its structured JSON report directly using
`stdoutArtifact`. SSH still requires the pinned host/key policy. Never use shell
strings to interpolate account tokens or credentials into commands.

Tests need structured case evidence or complete TAP totals, not merely exit 0.
Specify required cases/files for the backlog requirement being tested. Generic
fixture success is not evidence that distributed application cache invalidation,
durable callbacks, protocol delivery or the full stock-peer matrix is correct.
The node-loss test deliberately demonstrates the existing transient callback
boundary; it does not claim that this has become a durable outbox.

Unconfigured external gates remain blocked. A selected infrastructure profile
cannot claim release readiness. The release profile also requires strict BE/FE,
security/dependency, stock-matrix and authenticated/anonymous browser evidence.
Browser evidence must cover every expected route for ten minutes, retain browser
warnings/errors, and include matching observations of backend logs on all nodes.
Do not suppress signals or shorten observation to make the receipt green.

## Application cohorts and connected-node cache evidence

Use `with_cluster(callback, streamer: true)` for the real registry, cluster
subscriber, account renderer and a supervised strict stream-worker observer.
The endpoint is configured with `server: false`; no HTTP listener or protocol
connector is started. Small account fixtures are committed for independent
connections and registered by ID before commit. Exception teardown removes only
those rows, attempts every peer stop and drops only its unique fixture schema.

`QualificationCallGate` accepts a compiled module/function/argument operation,
not a mock. It can park inside an outer Repo transaction or a real cache lock.
Explicit release controls commit/rollback; monitored completion reports worker
death. SQL contention checks observe PostgreSQL lock state instead of assuming
that a sleep proves another claimant is blocked. The socket probe consumes actual
Streamer JSON, and any observed rendering/worker failure fails the cohort.

The application cohort covers warmed follower/following counts, address changes,
physical target cleanup, rollback, native stream coalescing, lock namespaces,
competing pending decisions and restart. Connected-node cache eviction is bounded
and synchronous before stream callbacks, with identity-only receiver messages.
Local locks are released before peer waits. This is not a durable cache outbox;
partitions, callback loss, full stock-peer protocol delivery and whole-release
qualification remain separate requirements. Do not close them from this cohort.

## Parent application ownership

HA qualification starts the parent application with an ordinary private SQL
pool and a real Cachex provider before application startup. It does not load the
unit helper that switches Sandbox to manual ownership. Background application
readers therefore have legitimate connections, while each peer still owns its
independent pool. Unit qualification keeps the existing Sandbox/Mox contracts.
The guarded committed-fixture helper supports both modes without sharing a
transaction between VMs or substituting fake application responses.

## Native events and cache-backed displays

The event cohort seeds real CommonAPI events in the private database and owns
their exact object/activity IDs before commit. Teardown removes only registered
rows, including exception paths. Two component VMs then run real locked Object
writes and render native status JSON and calendar downloads from warmed caches.
Replacement, explicit removal, rollback, HTTP-response eviction and restart are
separate assertions. Typed object invalidation sends only the ActivityPub ID;
the receiving backend reads authoritative SQL instead of accepting a cached body.

Authenticated partial-edit/banner tests exercise the complete API pipeline in
the single-node lane. Do not label the component persistence/display tests as
full multi-node API/federation qualification. Both lanes remain necessary, and
neither covers a disconnected peer or replaces the full browser/release gates.

## Retryable relationship cleanup

Qualification receipts retain bounded failure messages and argument-free stack
frames for each failed case, alongside its exact identity and status. This is
independent of verbose query logs and does not disable warnings or errors.

`test/pleroma/user_relationship_cleanup_test.exs` is the focused deletion cohort.
It uses real SQL edges and Follow/Undo envelopes, with faults introduced at
explicit cancellation and counter-update boundaries. The worker result, retained
edge, rolled-back envelope and completed earlier work are separate assertions.
Inactive/pending actors, missing compatibility envelopes, a concurrent remover,
and exact keyset batch sizes are covered without elapsed-time guesses.

Run this cohort with the existing credential, moderation-retention and deletion
integrity tests. All four files use the ordinary private Sandbox/Mox lane. Their
successful results are not a stock-peer delivery test, two-node worker failover,
or full release qualification. Do not recreate the source/deps/build/database
just to run another maintenance comparison.

The deletion cohort also drives the real Oban SQL engine in a uniquely named
private string queue. It checks persisted retry budgets, ready-before-delayed
work, due-time staging, a second attempt after cleanup failure, and outer SQL
rollback. Fixture due timestamps are advanced explicitly; no sleeps or invented
elapsed-time results substitute for scheduler behavior. These are engine-level
controls, not a complete live producer/listener or two-node worker failover test.


## Independently owned coverage inventories

A check may reference a source-owned inventory rather than trusting a child
process to describe everything it should have run. The receipt-test profile
uses this form in the BE tree. The standalone FE preflight validates the shared
engine and inventory without requiring a sibling BE checkout. Inventory files
are automatically source inputs when referenced by a check,
even if a job omitted them from its manual input list. Editing an inventory
invalidates that cohort and its dependents, not unrelated valid cohorts.
Changing the contract validator also invalidates cached proof.

```json
{
  "type": "cases",
  "artifact": "exunit.json",
  "inventory": {
    "root": "be",
    "path": "private-test-inventory.json",
    "suite": "relationship-cleanup"
  }
}
```

The referenced file has `schema: 1` and a `suites` array. A suite names its
`id`, evidence `type`, exact `cases`, and optional relative `files`. Required
files need an executed case; an excluded registration is not coverage.
TAP and Vitest suites use exact case names. Browser suites instead provide
exact `routes`, `nodes`, `authenticated`, and `observationMs`. Existing
inline checks remain supported, but adding an inventory cannot discard a
stronger inline obligation. Inventories are bounded to 2 MiB, 256 suites,
and 10,000 identifiers per list; paths may not escape or follow symlinks.

The CLI reports failures, exit state, hashes, and artifact locations without
reprinting a large diagnostic tail. Full bounded logs and receipts remain
available; no browser warning, backend error, or failing case is suppressed.

These controls do not prove that a route manifest includes every application
route, that stock peers have been tested, or that a browser soak occurred.
Complete route/peer registration and the real release runs remain required.

## Native catalogue query and committed-cache controls

Pleroma.RepositoryQueryProbe.capture/1 observes actual synchronous Ecto SQL
from the invoking process. It returns the operation result and ordered query
prefixes, excludes unrelated concurrent test processes, detaches on exceptions
and records no parameter values. A positive SQL control is mandatory: an empty
query list does not prove a query budget. It is not background-worker or HA
coverage.

Book catalogue discovery uses bounded SQL batches for references, latest Create
identity, creator profiles and current block/follow state. Metadata and viewer
authorization are read afresh rather than taken from cached DTOs or user structs.
Each request scans at most 64 candidate records and a lookahead; a wholly excluded
window advances its cursor without pretending the catalogue is exhausted.
Unknown references remain unresolved, not remotely fetched or silently created.

The committed-cache suite uses the existing private QA database outside sandbox
transactions. It deliberately keeps an old public Object in the real Cachex
cache while changing its SQL audience, proving the renderer does not rely on
transaction-only cache bypass. Setup commits atomically and teardown removes
only the fixture's exact object identities, user IDs and object-cache keys.
Do not run this suite against production.

These consumer controls are not a remote shelf snapshot/alias synchronizer,
circle-ranked recommendation engine, full matrix, browser soak or release gate.


## Native media storage consumers

UploadStorageFixture supplies tiny real files, unique marked media roots and a
single URL-decoding oracle shared by upload, API and migration cohorts. It owns
only its generated temporary root and makes no remote requests or backups.
The source-owned qualification-media-storage-inventory.json registers exact
test identities independently of the child report.

The cohort drives actual local publication, final-byte MIME/size admission,
configured and explicitly selected adapters, immutable metadata edits, current
SQL profile/resource references and the real migration CLI. S3 tests observe the
ExAws request boundary through the existing test implementation; they are not
live object-store durability or multipart-wire tests.

Avatar storage shares the configured uploader. Migration retains local files by
default and refuses destructive work on marked replica roots without explicit
operator acknowledgement. S3 retains its legacy filename mapping for old URLs,
but migration rejects lossy original names before cloud dispatch so distinct
local files cannot overwrite one key and then lose their source copies.

The fixture does not prove configured social-a/social-b/NAS synchronization,
power-loss recovery, partition repair or public-media access revocation. Those
operational qualifications remain required. Reuse the existing private QA tree
and database rather than cloning storage or recompiling separate test trees.

Inventory contracts are resolved before tool probing or command execution,
and checked again against the resulting evidence. Invalid cohorts block only
their dependents. Migration refusal controls acknowledge all cloud attempts
so a mock exception cannot masquerade as successful policy enforcement.

## Remote preview and cache policy cohort

`RemoteMediaFixture` uses a real tiny WebP and the actual decoder, preview
controller and Cachex entries behind a counted test HTTP adapter. It records
every attempted request before returning failures; rescued mock exceptions
cannot count as rejected work. The registered remote-preview inventory also
requires legacy controller, byte-representation and rolling-ban controls.

Original and preview requests share current fetch admission before reading
cached thumbnails. A signed URL is not a private attachment credential.
Nil and false entries in presence-based ban/failure caches are still hits;
nil is not a valid generated-preview decision and remains a refill boundary.
Remote avatar previews retain their signed URL while serving final bytes,
without persistent downloaded-avatar filename renames. Connected proxy-cache
purges, access-controlled uploads and live/browser cache behavior need their
own proof; this isolated cohort does not close those requirements.

## Counted signature-policy and key-rotation fixture

`Pleroma.NativeSignatureFixture` creates real RSA and Ed25519 signing
material, SQL-backed remote actors and independently assembled HTTP signature
bytes. It counts every actor fetch attempt and owns only its per-test cache
keys. Shared-cache claims use actual Cachex Courier concurrency rather than a
boolean authentication stub. Actor refresh failures and cache failures must
remain bounded; a successful historical key needs no network refresh.

The `native-signature-policy` inventory names all 50 distinct controls across
four test files. It includes legacy verification, immutable signing identity,
modern replay/body/authority admission, bounded dictionaries/key candidates,
explicit algorithm-family matching and fresh-key RSA/Ed25519 rotation. Its
private unit report is not portable-actor proof, live network delivery, a full
inbox/digest middleware test, cluster-global refresh budgeting or HA release
qualification. Portable transport and document-proof comparisons remain open.

Private-launcher guard failures report the failing line and exit status before
any namespace/database work. They do not print commands or caller/environment
values. Outside-root foundation and invalid-scope probes must reject the input
without creating a qualification result directory.

## Native DNS workload and frozen-source recovery

The native DNS workload uses real UDP queries from OTP to a counted loopback
fixture. It covers A/AAAA admission, partial failure, mixed public/private
answers, one shared caller-wait deadline and HTTP/redirect admission before
an adapter is called. The fixture changes only captured inet_db resolver
options in a serialized test VM and restores them; it does not contact public
DNS, clear shared caches or publish social activities.

Run the three suites through the existing private qualification launcher:

- `test/pleroma/http/bounded_lookup_test.exs`
- `test/pleroma/http/dns_resolution_budget_test.exs`
- `test/pleroma/workers/dns_retry_policy_test.exs`

Use `build_scripts/qualification-dns-workload-inventory.json` as the exact
58-case inventory. The owned worker tests include callback failures, deadline
expiry, caller disappearance and independent concurrent callers. A killed
BEAM worker does not prove cancellation of a native operating-system DNS
lookup. The worker-policy suite drives actual HTTP discovery/delivery, Cachex
TTL and SQL janitor paths: DNS failure stays retryable within the existing
attempt budgets and uses the 15-second failure cache, not the one-hour refusal
cache. Exhausted historical receiver retries are retired after three attempts,
while executing and fresh retryable work remain untouched. Actor lookup
preserves typed fetch failures instead of replacing DNS and policy refusals
with not-found; cached actors and invalid-input compatibility are retained.

DNS failure still returns `:unresolvable_address`, not the terminal
private-destination error. An absent A or AAAA record remains compatible; an
unanswered or temporarily failed family is not silently discarded.

`:http, :dns_timeout` defaults to 5,000 milliseconds for both families combined.
Only integer values from 1 to 30,000 are accepted; malformed or infinite
settings retain the default. This is a DNS validation budget, not a claim
that redirects, alternates, proof loading or the entire HTTP operation share
that deadline. The full alternate/portable-document comparison stays open.

The resolver preserves configured hosts-file, native and DNS lookup order.
Its isolated Kernel-backend binding retains typed failures because the general
inet dispatcher maps exhausted backend errors to NXDOMAIN. DNS URL authorities
are queried as absolute names, without local search-domain substitution.
Native and hosts-file controls qualify actual localhost resolution; native OS
work cancellation is still not promised. See the official
[inet error mapping](https://github.com/erlang/otp/blob/OTP-29.1.1/lib/kernel/src/inet.erl#L3508)
and [native error mapping](https://github.com/erlang/otp/blob/OTP-29.1.1/erts/etc/common/inet_gethost.c#L1947). The
loopback fixture selects DNS only inside its test VM. See the official
[OTP resolver configuration](https://www.erlang.org/doc/apps/erts/inet_cfg.html).

To recover exact source owners after a long audit, use
`build_scripts/qualification-frozen-source.cjs` with `--state`, `--requests`
and `--output`. The request JSON is an array of absolute `Path` and pinned
`SHA256` pairs. The locator reads only bounded, nonrecursive snapshot indices
and refuses stale bodies, corrupt recorded hashes and redirected roots. It
never rereads canonical source, fetches a repository or creates a backup.
Run its ten controls with `node --test build_scripts/qualification-frozen-source.test.cjs`.

## Private startup phases

The private launcher performs strict compilation once, then requires the
guard marker in the same no-start VM that runs ExUnit. Marker admission still
precedes application startup. Networking, complete source checks, exact case
inventories and independent PostgreSQL/EPMD teardown are unchanged. Bash 5
is required for its microsecond clock.

Each owned result directory has a small phase-timings.tsv file. Read it with
`node build_scripts/qualification-private-phases.cjs TIMINGS`. The explicit
`split` layout is only for an instrumented historical three-VM comparison.
Incomplete phases, failures, duplicate identities, overlapping windows and
invalid clock/status fields cannot claim success. Wall-clock timings are
diagnostics, not test coverage or a release receipt.

The source-owned private-phase inventory registers twenty Node controls.
A real isolated ExUnit comparison is still required before accepting a
launcher change. Reuse the existing source/deps/build/database; do not clone
them or create full backups to compare startup overhead.

## Verified private dependency reuse

The private launcher serializes its shared source, dependencies, build and
PostgreSQL installation with a nonblocking lock. Concurrent runs are refused;
there is no second source/build/database clone to conceal a race.

After a successful full strict compile, the dependency witness fingerprints
project and lock files, configuration, dependency and security-vendored trees,
dependency artifacts/manifests, the selected Elixir/OTP compiler and VM files,
real launcher scripts behind shims, default Mix tools/archives, and the compiler
environment. Internal links must point into fingerprinted
trees. Counts, bytes, scratch inventories and tool output are bounded. The
witness is a small atomic file in the existing private test build directory,
not an archive or a test-success receipt.

Only an unchanged witness permits the incremental compile's dependency-check
skip. Strict compilation still runs, and the same private marker, ExUnit case
inventory and teardown remain mandatory. Application source and application
build outputs do not pretend to be dependency identities. Content hashes, not
timestamps, identify inputs. Changed configuration, dependency sources,
vendored fixes, compiled dependency artifacts, compiler/VM files or flags
require a new full check; unsupported layouts, external links and malformed
tool probes refuse reuse rather than hiding the boundary.

The launcher removes the old witness before compilation and publishes another
only after success. A reused compile must retain exactly its admitted dependency
identity afterward. Interrupted or failed builds therefore cannot leave an
eligible old witness. Witnesses expire after 24 hours. Unknown environment
variables remain bound; only transport metadata and qualification-result
locations are transient. This is a trusted local build optimization, not
attestation against an adversary who controls the QA filesystem or compiler.

Use UNFATHOMABLY_QUALIFICATION_FORCE_DEPS=1 for consolidated release work.
The release plan requires both startup controls and the 39 real-shell witness
controls before BE qualification; its unconfigured external jobs stay blocked.
Neither dependency reuse nor a passing scoped suite replaces security/vendor
audits, full BE/FE tests, the stock-peer matrix, browser/backend soak or rollout.

## Interrupted owner reads and deterministic peer fixtures

Use `build_scripts/qualification-owner-snapshot.cjs` for a small explicit
owner batch. Each request contains an absolute `Path` and either a pinned
`SHA256` or the receipt's `CurrentSHA256`. A `BeforeSHA256` is not a current
identity. Conflicting identities are rejected, rather than guessed.

```sh
node build_scripts/qualification-owner-snapshot.cjs \
  --root /path/to/unfathomably-be \
  --state /outside-source/audit-state \
  --requests /outside-source/audit-state/owners.json \
  --output /outside-source/audit-state/frozen-batch.json
```

Each successfully read owner is stored atomically before the next file is
opened. A later missing file therefore does not discard the first pass. Reuse
is bound to both owner path and expected digest. Cached bodies describe that
pinned version, not the current filesystem; retain live hash guards before
source application or qualification. The CLI prints metadata only, not full
source bodies. Do not create repository, dependency or build clones as recovery.

`NativeDocumentPeer.scoped_url/2` gives cache-sensitive fixtures an identity
independent of their ephemeral TCP port without rewriting legacy wire targets.
`NativeTimelineFixture.create/3` creates objects first and then delivers their
Create envelopes in an explicit permutation. Publication times and object IDs
must not accidentally stand in for activity-ID pagination. The source-owned
`qualification-native-discovery-inventory.json` selects the cursor and batch
barrier cohort; it is not the stock-peer matrix or full release qualification.

## Explicit qualification cohorts

`qualification-cohort.cjs` combines explicitly independent test jobs before
starting a runtime. It accepts the existing runner plan format plus a `batch`
on selected jobs: `family`, `independent: true`, `mode`, `files`, and `pins`.
`env-files` additionally names `fileEnv`; `argv-files` requires the selected
files to be the exact command suffix. Every source and inventory input needs
a pinned `SHA256` or `CurrentSHA256`. Before-only and conflicting pins fail.

Only exact case contracts can be combined. Commands, command roots, tool
probes, environment policy, profiles, prerequisites, report formats and reuse
policy must agree. Browser observation windows are never merged. Repeated
cases with identical file ownership execute once; conflicting case ownership
is rejected. Case/file contracts and original inventory inputs are retained.

```sh
node build_scripts/qualification-cohort.cjs plan \
  --manifest /outside-source/explicit-jobs.json \
  --output /outside-source/cohort-plan.json
node build_scripts/qualification-cohort.cjs run \
  --bundle /outside-source/cohort-plan.json \
  --profile focused --state /outside-source/cohort-results
```

Planning is non-executing and does not overwrite older bundles. Source pins
are checked before and after running, including evidence reuse. Each original
finding receives its cohort receipt key, input identity and passed/failed/
blocked/not-run state. Requested case slots and distinct executed slots are
reported separately, so rerunning or deduplicating controls is not new coverage.

An opt-in independence declaration is an engineering assertion, not automatic
proof that a suite is isolated. Resolve shared cache/fixture identities first.
Pins and bundle hashes protect trusted local continuity, not an adversarial
QA host. A passing cohort does not close peer audit rows, replace full tests,
security/vendor/dependency audits, stock-peer tests, browser/backend soaks or
HA deployment. Unconfigured release jobs remain required and blocked.

The BE and FE copies are identical; only one focused tooling suite is owned
by `qualification-cohort-inventory.json`. The planner makes no runtime UI
changes and creates no repository, dependency, build or database clones.


## Bounded source barriers and intentional refusals

The BE and FE runners now bound source identity work to 4,096 files, eight MiB
per file, 64 MiB total and 64 directory levels. Files are hashed in 64 KiB
blocks, duplicate owner paths are read once, and empty directory traversal is
bounded too. A job may tighten these limits through sourceBudget using files,
fileBytes, totalBytes and depth; it cannot raise the shared upper bounds.

For a negative control, kind must be check. expectedExitCode is explicitly
nonzero, and a refusal check must agree with it. Test jobs still require their
ordinary successful process and exact coverage. A bare exit status is not
enough to claim that a preflight, authorization or formatter gate worked.

Example refusal check:

    {
      "type": "refusal",
      "artifact": "phases.json",
      "exitCode": 1,
      "failedPhase": "format-preflight",
      "phases": ["source-pins", "format-preflight", "database-start", "tests"],
      "postconditions": {
        "sourceUnchanged": true,
        "databaseStopped": true,
        "ownedProcesses": 0
      }
    }

The report has schema 1, phases in that exact order, and those postconditions.
Before the expected refusal, phases are passed with code 0. The named phase is
failed with the declared exit code. Later phases are not_run, with no exit code
or start/end timestamps. Earlier crashes, additional work, wrong postconditions
and timeouts do not pass. The harness must measure its postconditions, not
copy expected values into a report. Reports are trusted local evidence, not
attestation against an adversarial QA host.

Both successful and unsuccessful child runs receive a fresh source identity
check. Failure receipts include failureStage and before/after identities when
available; dependent jobs report blockedBy. This distinguishes inventory,
source, tool-probe, process and evidence problems without rewriting a runtime
defect to fit a broken test launcher.

qualification-runner-barriers.test.cjs uses tiny temporary files and ordinary
Node children only. Its source-owned inventory has 32 exact controls. It does
not start PostgreSQL, BEAM, a browser or an application, and does not replace
private-launcher, protocol, security, page-soak or production qualification.


## Pure-module contracts without a backend boot

Use `build_scripts/qualification-pure.exs` for a bounded, trusted source-owned
inventory of query/normalization contracts. It compiles the selected current
source files, rather than treating a warm project BEAM as proof of that source.
The existing warm dependency paths must already be available; this lane neither
downloads dependencies nor creates build, source or database copies.

```sh
elixir -pa '/owned/qa/source/_build/test/lib/*/ebin' \
  build_scripts/qualification-pure.exs /owned/qa/source \
  build_scripts/qualification-pure-pagination-inventory.json \
  /owned/qa/evidence/pagination-cases.json
```

The helper loads only unexecuted Repo metadata from a warm project path, then
removes that path before compiling selected current sources. Dependency paths
remain available. Already-loaded target modules still trigger fatal compiler
warnings; nothing suppresses warnings to accommodate an old project BEAM.
The report records this bootstrap separately from source and case evidence.

The evidence directory must already exist and the report must be new. Source
inputs are contained regular files with no symlink components, capped at 64
files per list and 128 KiB per file. An inventory has at most 256 unique cases;
every selected test file must declare cases. Compilation warnings are failures.
The lane rejects a running backend/Repo before and after the suite, checks source
identities around execution, and records each actual ExUnit result and runtime.
Missing, extra, skipped, excluded or failed cases cannot qualify the inventory.
The shared runner consumes its JSON using a `cases` check with the inventory's
exact case IDs and required files.

The first profile has 18 contracts against the actual `Pleroma.Pagination`
module, including existing and missing exclusive cursors, joined binding
ownership, ordering and limit bounds. Its small fixture interpreter checks the
Ecto predicate actually built by that module; it is not a SQL adapter test.
Database execution, transaction/race fixtures, full compile/lint, protocol
matrix, browser soak and live HA gates remain required independently.

Do not add setup that starts a Repo, application or background workers to this
profile. Such tests belong to the private database/application cohorts.

## Shared launcher recovery

The private unit launcher selects literal pinned tests with Elixir's `-r` and
`-e` options. Its formatting preflight uses `--check-formatted` before starting
PostgreSQL. A dry run alone is not a formatting gate.

Every private run writes `phases.json` with actual command timings and exit
statuses. The parent independently checks source hashes and stopped PostgreSQL,
then counts surviving processes in the child network namespace. An earlier
selector crash, a later phase that ran, or a dirty teardown cannot qualify as
an intended formatting refusal. Phase evidence supplements, not replaces,
exact ExUnit case receipts and all consolidated release requirements.

Reuse this one locked QA source/dependency/build/database installation. Do not
copy it per cohort. Keep unique small evidence directories and transfer only
the explicitly changed source owners.

<!-- end of qualification-infrastructure.md -->
