# Upstream matrix: indexed recipients and recovered coverage

## Scope and honest progress

This checkpoint fixes one confirmed incoming interoperability defect. It does
not close the full upstream matrix audit.

The frozen metadata window is `2026-09-22T13:59:07Z` inclusive through
`2026-10-01T00:00:00Z` exclusive, using commit dates rather than author dates.
Official paginated responses identify 1,412 commits across 33 changed sources;
metadata collection is complete for 52 of the 53 selected source branches.

`UPSTREAM_MATRIX_COVERAGE_2026-10-01.csv` records each selected branch and
collection outcome. `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` records every commit,
its full identity, dates, official URL, disposition and evidence. Metadata and
title screening are not patch review. `unreconciled_or_unreviewed` means prior
patch-level evidence must be reconciled or the patch must still be reviewed;
it is not permission to repeat a completed review. Earlier qualified batches,
including the identity-proof checkpoint, remain documented separately.

Pleroma's official repository now serves Forgejo, not the historical GitLab
API. The collector uses the official Forgejo commit endpoint. microblog.pub's
public v2 RSS head matches the earlier recorded head, and its latest entries
predate this window. The RSS parser prohibits DTDs and external entities.

The historical FediGroups repository mapping is not verified. A bot-challenge
response from an unrelated or unverified repository is not evidence of zero
commits. This exception remains open. Zero counts for a selected branch, such
as PeerTube develop, do not imply that stable or security branches are inactive.

## Confirmed Mbin interoperability repair

Upstream Mbin fixes recipient serialization in
[commit cf95b04400ff](https://github.com/MbinOrg/mbin/commit/cf95b04400ff).
PHP's `array_unique()` can retain sparse indexes; JSON then contains a numbered
object instead of the intended recipient array. Mbin's upstream fix restores
array indexes before encoding.

Unfathomably cannot repair already-deployed remote senders. Its receiver now
recognizes only a nonempty object whose keys are canonical nonnegative decimal
indexes and whose values are valid object identifiers. It normalizes that
specific shape through the existing recipient sorting and deduplication path.

The compatibility path accepts at most 1,024 entries and ten bytes per index.
The index bound permits legacy 32-bit PHP indexes while limiting key work; no
array allocation follows the highest sparse index. Empty objects, named keys,
leading zeroes, signs, malformed values and oversized objects remain rejected.
Existing singleton identifier and ordinary array behavior is unchanged.

A real Note-schema regression also exposed an earlier shared-normalization
layer that discarded the dictionary before the Ecto caster could run. Both
layers are repaired. Existing unrelated-follower-collection filtering remains
in effect. No new audience, actor resolution, visibility or delivery authority
is inferred from the numbered object.

## Qualification

- Original caster: 6 of 10 new cases passed; four reproduced failures.
- Caster-only repair: 226 of 227 affected tests passed; the real Note regression
  demonstrated that shared normalization also required repair.
- Original code with expanded regressions: 27 of 33 cases passed; six failed.
- Both normalization layers repaired: all 230 affected validation tests passed,
  with warnings treated as errors.
- Changed-source formatting and strict compilation passed.
- Strict scoped Credo retained its existing 12 findings and introduced zero
  new findings. This is not a claim that the entire repository has no findings.

The production rollout uses the qualified formatted source, immutable hashes,
scoped source/build backups, peer-preserving drains, production-compiled caster
probes, full core-source parity, unchanged frontend artifact checks, readiness,
replication and application-journal inspection. Live outcome is recorded in the
continuity ledger; no production posts or reactions are used as test fixtures.

## Other concrete patch assessments retained

Manyfold's new Duet service uploads G-code to a configured printer and can start
hardware printing. That is not an implementation of federated model browsing,
file downloading or model uploads. It is not ported into Unfathomably's existing
model workflows, which have no printer endpoint or printer-control subsystem.
Related tests and dependency changes still require their own dispositions.

Mitra's group-profile retention and deletion-accounting diffs are retained for
local assessment. Its exclusive post-table lock is not blindly copied into an
active-active backend. Local retention rules, deletion concurrency and counter
ownership must be established before applying an equivalent repair.

The remaining matrix review, including adapter-level response memory bounds
and maintained security branches, remains open. No overall completion is
claimed by this checkpoint.

<!-- end of UPSTREAM_MATRIX_RECIPIENTS_2026-10-01.md -->
