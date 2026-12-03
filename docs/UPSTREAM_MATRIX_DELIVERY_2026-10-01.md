<!--
Project: Unfathomably federation matrix audit
File: UPSTREAM_MATRIX_DELIVERY_2026-10-01.md
Purpose: Record the Mastodon delivery-ordering review and local adaptation.
Responsibilities: Evidence, invariants, regression scope, and qualification.
This file does not claim completion of the full 53-source matrix review.
-->

# Mastodon delivery ordering: October 1, 2026

## Frozen review window

The official Mastodon `main` history after `2026-09-22T13:59:07Z` and before
`2026-10-01T00:00:00Z` contains **101 commits**, not the earlier estimate of 97.
The official REST response supplied 100 entries on page one and one on page
two; page two had no next-page link. Enumeration is not full patch review.
Raw responses are retained in the private `uf-matrix-delivery-20261001`
evidence directory.

## Reviewed upstream change

[Mastodon 7f1c83c4: limit account-deletion recipients with reach filters](https://github.com/mastodon/mastodon/commit/7f1c83c4f6b4d7edd948879d282ac34bf298f156)
introduces tracked actor reach and removes its reach filter after scheduling
account-deletion delivery. Its fallback to broad fanout for legacy, saturated,
or incompletely tracked accounts is important to the design.

Unfathomably's object delivery receipts are not a complete actor-reach filter.
Unsigned fetches and compatibility routes make it unsafe to narrow account
deletion using those partial observations. We have not copied the Bloom-filter
optimization or changed account-deletion fanout.

## Local defect and repair

`Publisher.recipients/2` deleted an object's delivery receipts while selecting
Delete recipients, before inbox jobs were inserted. If insertion failed, or
only part of the batch was scheduled, a retry could no longer discover the
non-followers recorded by those receipts.

Recipient selection is now read-only. Receipts are cleared only after
`do_publish/3` reports successful scheduling, including relay jobs. Errors and
exceptions retain them. Federation-disabled calls and non-Delete activities
do not consume them. Already-queued jobs retain their serialized payloads;
existing job uniqueness prevents a partial retry from multiplying delivery.
This is a scheduling guarantee, not a claim that every remote inbox accepts
the eventual HTTP request.

Eight isolated regressions cover failure, partial enqueueing with a real
durable job, complete success, blind recipients, disabled federation,
non-Delete activities, exceptions, and relay failure. No production activities
are created to qualify this change.

## Qualification and rollout requirements

The original publisher passed three of the eight new tests and failed all five
receipt-preservation cases at the missing database receipt assertion. With the
repair, all **61 tests** in the new and existing publisher suites passed. After
correcting a new test query's lint finding, all eight new regressions passed
again. Warnings-as-errors compilation and changed-file formatting passed.

Strict affected-file Credo comparison retained **22 baseline findings and 22
current findings, with zero newly introduced findings**. This is not a claim
that the whole repository is strict-lint clean. Expected invalid-signer/key
diagnostics and existing incomplete NodeInfo mocks appear in the test output;
they were not disabled to produce a quiet log.

The rollback-capable rollout requires social-b before social-a, exact source
parity, planned drain, strict production compile, functional runtime probes,
read-only HTML checks, two-node readiness, and replication verification.
Deployment identity, node evidence, and remaining audit work are recorded in
the operations continuity ledger. No schema or dependency change is involved.

The FE does not change in this backend-only batch. The full matrix objective
remains unfinished; this document records one selected implementation slice.

The separate [Mastodon cc10de7b account-deletion confirmation patch](https://github.com/mastodon/mastodon/commit/cc10de7b97ba491f5633307d3dc417c786877a07)
was also captured and reviewed. It changes a Mastodon-specific username
challenge and account-identifying copy, not federation permissions. No local
confirmation-workflow adaptation is included in this delivery repair.

<!-- end of UPSTREAM_MATRIX_DELIVERY_2026-10-01.md -->
