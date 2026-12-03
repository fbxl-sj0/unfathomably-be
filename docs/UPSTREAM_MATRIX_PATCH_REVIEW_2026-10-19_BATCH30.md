# Upstream matrix follow-up, batch 30: forwarded Update authenticity

Date: 2026-10-19

## Finding

The Oct. 2026 Discourse ActivityPub changes narrowed delegated authentication
for nested Announce activities to Create and added a forged-Update regression.
The Oct. 18 matrix reconciliation separately identified a local coverage gap:
the group Announce Update test used the same payload in the wrapper and in the
author-origin fetch, so it did not prove that a forwarded group could not
substitute a different body.

## Change

The existing canonical BE Announce test now supplies a forged inline Update
body while the mocked author-origin activity retains the canonical body. The
assertion requires the stored object to contain the canonical body. No runtime
authorization behavior was changed in this batch.

## Qualification and deployment

The focused Mix test remains unqualified. This Windows environment cannot
build the existing `majic` dependency because `arpa/inet.h` is unavailable;
WSL and local Docker/Podman are not installed. Do not treat source inspection or
test collection as a passing test, and do not deploy this regression-only
change until it passes on a supported Linux test runner.

No frontend files, live nodes, databases, backups, migration controls,
guardians, or supervisor state were changed. The existing `erl_crash.dump` was
preserved.

## Matrix accounting

The reconciled corpus remains 52 behavior lanes and 53 source-census entries,
with 52 resolved source heads and the hosted FediGroups source mapping
unverified. The Oct. 19 supplement recorded 23 refreshed resolved heads before
the later numbered patch-review batches. Those later reports include
overlapping platforms, so the current aggregate is still not deduplicated and
no new whole-matrix numerator is claimed.

Remaining work includes deduplicating numbered batch coverage, refreshing the
remaining source heads against the census, obtaining clean Streams security
context diffs, resolving FediGroups' source mapping, and auditing group actor
deletion and rejected remote moderation behavior.
