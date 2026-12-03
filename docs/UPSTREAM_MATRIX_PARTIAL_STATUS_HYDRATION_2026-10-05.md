<!--
Project: Unfathomably peer audit
File: UPSTREAM_MATRIX_PARTIAL_STATUS_HYDRATION_2026-10-05.md
Purpose: Record the native partial-status and server-filter comparison.
Responsibilities: Explain the shared selector contract and qualification scope.
This file does not claim a complete release, deployment, or permission audit.
-->

# Partial social status hydration

## Peer lesson

Pixelfed commit
[`d2435551fd62b1139facdd79dc590f18f862ad1c`](https://github.com/pixelfed/pixelfed/commit/d2435551fd62b1139facdd79dc590f18f862ad1c)
checks the status and its account identity before reading nested author fields
in hashtag discovery. It also preserves its existing blocked-account and media
rules. The portable lesson is an explicit renderable-entity contract, not a
requirement that every discovery entry contain a photograph.

## Native repair

The shared FE `makeGetStatus` selector previously checked only whether the outer
account was truthy. An incomplete boosted original could then raise while its
account ID was read. An absent original was converted into a null reblog and
the boost shell was presented as though it were an independent post.

The selector now requires an account identity for the outer post and, when a
boost reference exists, a loaded original with an account identity. Incomplete
records return null. Immutable store updates make them renderable once their
dependencies arrive. The raw boost reference remains in the store; neither
the post nor its pending hydration work is deleted.

`NativeDiscoveryArticle` uses this real selector. Its existing bulk hydration,
eight-second timeout, native-details fallback, and late-arrival recovery are
retained. Standalone catalogue documents do not need a social account. Valid
text-only social posts do not need media attachments.

## Filter compatibility

The same selector was clearing normalized server-provided filter matches when
the backend supported the V2 filter API instead of the legacy client-side
matcher. It now retains the server matches from the displayed original, also
for boosts. Legacy matching, profile username constraints, and the legacy
own-post exemption are unchanged. Modern server matches are not replaced by
legacy local regular expressions or discarded based on the author.

This is a presentation-data correction. It neither grants access to a private
post nor changes backend visibility, block enforcement, filter normalization,
or the existing warning/hide rendering policy.

## Qualification and remaining scope

New selector and workflow tests exercise missing authors and originals,
hydration recovery, timeout and failed-fetch fallback, stale request completion,
standalone records, text-only posts, profile username checks, legacy filtering,
and modern server-filter preservation. The baseline substitutes the exact
frozen original selector rather than mocking selector results.

Test fixtures use complete account-schema data and real backend feature
detection. Mastodon 3.5 exercises legacy filtering; Mastodon 4.3 exercises V2.
The initial malformed fixture run is not regression evidence.

The final qualification result and original-code comparison are recorded in
the native-095 audit artifacts. Existing source-card and participation workflow
tests are controls. Scoped success does not prove the wider backend discovery
serialization and visibility comparison, all-page browser soak, consolidated
release gates, or HA deployment. Those remain open in the matrix ledger.

<!-- end of UPSTREAM_MATRIX_PARTIAL_STATUS_HYDRATION_2026-10-05.md -->
