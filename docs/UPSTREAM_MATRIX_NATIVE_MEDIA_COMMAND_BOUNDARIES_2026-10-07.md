<!--
    Project: Unfathomably native peer audit
    File: UPSTREAM_MATRIX_NATIVE_MEDIA_COMMAND_BOUNDARIES_2026-10-07.md
    Purpose: Record media execution lessons and concrete native repairs.
    Responsibilities: Explain command bounds, evidence and unfinished isolation.
    Does not claim full codec sandboxing, HA migration exclusion or deployment.
-->

# Native media command boundaries

## Peer lessons

[Discourse 1470aec](https://github.com/discourse/discourse/commit/1470aec65a9c9d11489e8c2fead981fc9965b441)
adds child-process denial to its isolated image workers. Both its runtime and
regression patch were read. This is not a reason to disable process creation or
networking for the whole BE VM.

[Pixelfed 3c9a8d2](https://github.com/pixelfed/pixelfed/commit/3c9a8d22fe80de5261636c3f097603ba30a3baa0)
excludes overlapping cluster-wide cloud media migration jobs. Its complete patch
was also read. Native local uploader adaptation does not own HA synchronization;
this comparison remains open. A required per-node replica task must not be
disabled merely because a shared storage migration should run on one server.

## Concrete native defects and repairs

The preview receiver previously started a new timeout after every output chunk.
An active or malicious decoder could therefore retain a processing slot much
longer than the configured operation timeout. The shared media command runner
uses one monotonic deadline and checks it before receiving queued messages.

A caller deadline alone is not sufficient: closing an Erlang port closes pipes
but does not guarantee termination of a silent OS process. Commands now run
under an independent GNU timeout/gtimeout watchdog with an immediate KILL at
expiry. No `--foreground` or numeric-PID kill race is introduced. The separate
receiver still caps combined output and handles nonzero statuses normally.
See the [GNU timeout manual](https://www.gnu.org/software/coreutils/manual/html_node/timeout-invocation.html).

The watchdog is a required runtime dependency for these command paths. Debian
and Ubuntu provide it in coreutils; other installations need a compatible GNU
`timeout` or `gtimeout` on the service PATH. If absent, previews return a normal
dependency failure and optional metadata remains optional. There is no fallback
to an unbounded command. Existing preview timeout and output settings remain
effective; ordinary metadata commands default to five seconds and 64 KiB output.

Preview files are exclusively created, chmod 0600 before input is written, and
removed after processing. Failed HTTP response bodies are not decoded. Existing
negative preview caching remains in place for deterministic failures.

Video probing selects `v:0` rather than combining every stream's CSV dimensions.
It reads JSON, accepts only positive integer dimensions and returns a contextual,
structured optional-metadata failure instead of relying on conversion exceptions.
The existing missing-probe fallback is retained, not counted as a new defect.
Audio probing and
fallback blurhash commands use the same bounded runner. Audio duration/bitrate
representation is unchanged.

## Scoped evidence and limitations

The required inventory contains 35 cases: 15 real command/port/watchdog cases,
six fetched-preview lifecycle cases and 14 optional metadata cases. A silent
TERM-ignoring process has a separate termination check. The fixture uses only
private local processes and files, not production media or remote HTTP.

Two baseline cases demonstrate the original renewable timeout and decoding of
failed HTTP response bodies. The first attempts exposed harness defects: a reserved
ExUnit context key, missing cache mock setup and an incorrectly named Mox cleanup
callback and an assumption that every failed Mix test run exits with status 1.
Those attempts are preserved and are not defect proofs. Missing ffprobe was
already optional; the malformed-output comparison changed diagnostics, not a
proven upload crash. Neither is counted as an original behavioral failure.
The corrected baseline and final required cases have separate result artifacts.

These are command lifecycle bounds, not complete codec isolation. Child creation,
filesystem/network confinement, process-group escape and resource limits still
need architectural comparison and qualification. The primary image-analysis
path through Mogrify and eblurhash also remains to compare; only its command
fallback changed here. Combined stderr/stdout behavior is retained, not proven
to be a separate binary-preview diagnostic channel.

Real codec interoperability, existing regression suites, consolidated strict
types/lint/builds, dependency/vendor/security gates, HA media maintenance,
migrations, rolling deployment and every-page ten-minute browser/backend soak
remain required. No production content is created by this batch.

## Resource continuity

The existing private source, dependency, build and PostgreSQL workspace is reused.
Overlays are about 12 KiB each and contain only owned source/tests and harness
metadata. No full source tree, dependency tree, build tree, database copy or full
backup is created. Each qualification invocation shuts down its private database.

<!-- end of UPSTREAM_MATRIX_NATIVE_MEDIA_COMMAND_BOUNDARIES_2026-10-07.md -->
