# Upstream Matrix Patch Review, 2026-10-19, Batch 46

## Scope

This batch closes the outstanding narrow qualification attempt for the
Discourse ActivityPub group-Update canonicalization work. It does not claim a
full Mix test or full matrix review.

## Patch lesson and existing implementation

Discourse ActivityPub commits `bfa925d4b0174223733c4c35aa62025dc4c48fb7` and
`c4da09efac7a2335b2408fe98557bd26791c8278` narrow when an announcing actor's
signature can authenticate an embedded activity. The security lesson is that
the group wrapper may carry a forwarding hint, but it must not let the group
signature authorize substituted content attributed to another actor.

The canonical BE already contains `Pleroma.Web.ActivityPub.GroupActivityVerifier`.
For a foreign-actor activity it fetches the embedded activity ID, then checks
the fetched identifier, type, actor, and actor-origin relationship before
returning the canonical object. The existing regression gives the forwarded
and fetched Update different content and asserts that the author-origin body is
used. No source edit was needed in this qualification slice.

## Qualification evidence

- The existing test file ran in an isolated Elixir 1.20.1 / OTP 29 harness and
  reported 8 passing cases, including the cross-origin Update body assertion.
- The harness compiled the actual verifier source and loaded the actual
  regression test file. It supplied minimal stubs for `Pleroma.DataCase`,
  `Utils.get_ap_id/1`, and the remote fetcher. This establishes the pure
  canonicalization behavior but does not exercise the production helper,
  database sandbox, fetcher implementation, or Mix application startup.
- The full targeted Mix command did not reach ExUnit. The first invocation
  lacked `uname`; the next exposed Make's splitting of the checkout path. With
  those invocation issues corrected, `:majic` still failed before test
  execution because the Windows OTP installation supplies an MSVC `ei.lib`
  while the available MSYS2/Cygwin GCC toolchain cannot link that library.
- The temporary test harness, logs, and drive aliases were removed. Existing
  build caches were retained. No live environment was touched.

## Result and remaining work

The cross-origin canonicalization logic has narrow isolated evidence, but its
project-level Mix qualification remains open. Use a Linux-capable nonproduction
runner for that test; do not treat the isolated pass as a full BE suite pass.
The reviewed Discourse change is already represented in source, so no changelog
entry or deployment was made for this batch.
