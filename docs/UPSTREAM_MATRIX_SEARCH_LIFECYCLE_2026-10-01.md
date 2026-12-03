<!--
Project: Unfathomably upstream matrix audit
File: UPSTREAM_MATRIX_SEARCH_LIFECYCLE_2026-10-01.md
Purpose: Record the concrete local search lifecycle defects and qualification.
Responsibilities: Separate upstream evidence, local repairs and audit coverage.
Does not claim completion of the full matrix or a literal upstream code transplant.
-->

# Search lifecycle checkpoint

## Upstream lesson and local evidence

[Mbin 4ac81cdcc043e575840325847cc7d5f448999c73](https://github.com/MbinOrg/mbin/commit/4ac81cdcc043e575840325847cc7d5f448999c73)
guards cancellation before a request controller exists. Unfathomably already
had that nullable guard. Reviewing the adjacent local workflows found different,
actionable defects: queued input changes did not invalidate active requests,
cleared inputs could receive old results, registration checks captured old
backend capabilities, and composers shared throttling while their declared
request controller was never assigned.

## Repairs

- Each search owns a request scope. Changing the input immediately invalidates
  the old request, before waiting for a throttle or debounce interval.
- Response callbacks check ownership even if a transport resolves after abort.
- Clearing a field or leaving its page cancels active and queued requests.
- Registration username checks use the current backend capabilities and the
  current username/domain pair, including delayed not-found responses.
- Each composer ID owns its account throttle and request signal; account, tag
  and emoji responses cannot overwrite another input or composer.
- Existing actor lookup rules, API endpoints and timing bounds are retained.

The Worlds catalogue test also received a pre-existing brace-style correction;
its behavior was not changed in this checkpoint.

## Qualification and security dependencies

The original source fails 22 of 23 focused lifecycle regressions. The repaired
source passes all 29 focused tests, including tests whose mocked transport
deliberately resolves aborted requests. Full frontend, read-only audit-guard,
strict lint, style, translation, type, build and dependency results are retained
with the immutable release evidence. No production registration or test posts
are used to qualify these behaviors.

The dependency gate identified newly published advisories, not an application
exploit. Patched compatible lines are DOMPurify 3.4.16, fast-uri 3.1.8,
brace-expansion 1.1.21 / 2.1.7 / 5.0.12 and Undici 6.28.1 / 8.11.2.
No advisory exclusions or incompatible major-version overrides were added.
The existing ESLint/plugin peer-range warning remains visible; functional
strict lint qualification is separate from advertised peer compatibility.

Primary advisory references:

- [DOMPurify detached subtree handler advisory](https://github.com/advisories/GHSA-p98j-92pf-mc4p).
- [brace-expansion quadratic expansion advisory](https://github.com/advisories/GHSA-q2hr-2g5m-vwhr).
- [fast-uri host normalization advisory](https://github.com/advisories/GHSA-hrr3-gc8f-f4qj).
- [Undici TLS connect-options advisory](https://github.com/advisories/GHSA-w293-vg96-wgc3).

## Coverage boundary

This closes one additional Mbin ledger row through a locally evidenced workflow
repair. It does not close the 53-source matrix. Metadata capture, patch review,
implementation and deployment remain separately accounted for; earlier qualified
checkpoints must be reconciled rather than repeated.

<!-- end of UPSTREAM_MATRIX_SEARCH_LIFECYCLE_2026-10-01.md -->
