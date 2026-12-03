# Native browser workflow comparisons and gate repairs

Checkpoint: `native-api-ui-103`. Overall matrix work remains incomplete.

## Native comparisons

- Discourse `685a76229058bfb9a5589675cf22e989ceb6ea56`: exact group
  selection is already expressed by the native event organizer's awaited
  group-ID selection and retained-value check.
- Discourse `b37bffb0de779eb9f957f0be069fda9378b8c110`: the native
  drivers use Playwright `fill`, not the split Capybara input adapter.
- Discourse `bb36a20d04a3f28aa05186d4dcd388e87cb1a13c`: the native
  select does not need an extra popup-collapse click; selection and returned
  state are asserted rather than toggling a picker blindly.
- Forgejo `eb88aa294b79030afb01539a089dd93944acd409`: native driver
  mutations are sequential one-shot operations. The shared task wrapper
  rejects repeat names; waiting is separate from mutation replay.
- Discourse `59a8a50e1ee868d26d7504f172bdf62fd1032ff8`: native group
  selection is owned by an exact-ID locator operation, not fuzzy raw row
  clicking or a foreign SelectKit page object.
- Mastodon `e5fc481ab6685bf091b6c800b7ccff9e0e78087f`: native
  `/statuses/new` opens the composer modal and redirects home. No standalone
  publish/deck route is retained for post-submit return matching.

These are applicability decisions, not claims that every browser page or
matrix lane has passed current release qualification.

## Browser signal coverage

The shared native workflow contract previously omitted console warnings and
WebSocket transport errors. It now records both. An expected error allowance
cannot hide a warning, and an update on another connection cannot erase a
WebSocket failure. Existing page-exception, HTTP 5xx and failed-request checks
remain in force.

Nine dependency-free hook tests include deliberately uncompleted workflows.
They inspect failure diagnostics without fabricating a successful direct
interaction.

## Bounded disposable builds

The build helper now resolves source/output paths before writing, rejects
overlapping layouts, excludes checkout Git metadata and stops failed tar
copies before invoking Docker. Cleanup and ownership-restoration errors can
no longer turn a successful build into a false passing resource gate; an
original build failure still takes precedence.

Ten tests use tiny source fixtures, real Bash/GNU tar where safe and mocked
Docker commands. Unsafe-layout tests stub tar too, including the frozen-old
comparison, so they cannot reproduce an unbounded recursive copy.

## Evidence and scope

All 19 focused tests pass. The final contract retest passes its overlapping
nine cases. Strict CommonJS lint is clean on three files, and 11 assertions
fail against frozen old owners.

The batch retained two changed-file preimages totaling 44,244 bytes. No real
Docker build or full checkout copy was run. Temporary fixtures are removed
only after verifying their physical parent and invocation ownership marker;
historical audit artifacts and user backups are untouched.

Complete primary/source hashes, native exit statuses and scope limitations
are recorded in `native-103-qualification.json`. Consolidated release,
real-browser matrix/soak and HA deployment gates remain open.

