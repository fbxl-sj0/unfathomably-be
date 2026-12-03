# Upstream matrix patch review, 2026-10-19 batch 9

This slice continues the current-head audit. It does not change the matrix-wide
completion count, which remains unreconciled against the canonical source
ledger.

## ActivityPods

- Current head observed: `447325b127c7325b0be1d0a9dbc2783ca0c436e9`
  (profile-picture compression merge, 2026-10-19).
- `1ddefe9fe00754aa1adf4bcd1d0e2eb35b7188e7` compresses profile images before
  upload. This overlaps the already implemented Unfathomably FE image-size
  safeguards; it is not counted again as new work.
- `3a65fa06d3ade9806569d4383d78a1f7e911bcb3` uses an ActivityStreams object's
  HTTP(S) `url` as an action in ActivityPods' mail-notification template.
  That is a Pod-provider email workflow, not a Mastodon notification action
  contract. No transplant is justified without equivalent notification payload
  semantics and link-safety behavior.
- `0510fe53a4bb973bf5bf25c0ae3ef9c5509b13d2` queues bulk Solid
  `interop:All` delegated-grant creation/deletion. Its authorization registry
  and grant model are specific to Solid Pods, not ActivityPub follows or group
  permissions. No direct port.

## Pleroma

- Current head observed: `687fa6e1b222ec3ebd1d7eb400b579ea86333312`
  (documentation/tooling merge, 2026-10-04). The latest reviewed source-side
  reliability change in this range is `6a5ca6213a7965094769b7e51658c958984972ce`,
  enabling the Oban reindexer to reduce `oban_jobs` index bloat.
- Canonical BE already configures `reindexer: [schedule: "@weekly"]`; the
  feature is present and matches Oban's documented weekly schedule. Do not add
  a duplicate plugin or schedule.

## Streams

- Current head observed: `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`
  (release merge, 2026-08-14).
- Patch reviewed: `cde71321d9d7e8c37a333286a5aefa5300773d21` ("group issue")
  changes `activity_sanitise/1` to preserve strings and arrays, then decodes
  and re-encodes present values through Streams' `ASObjectStorage` in
  `item_json_encapsulate/2`. This is coupled to Streams' own storage wrapper
  and changes a security-sensitive sanitization boundary. No matching defect
  has been reproduced in Unfathomably, so no code was copied.

## Diaspora*

- Current head observed: `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5`
  (Zeitwerk merge, 2026-07-28). The visible 2026 history is Ruby loader,
  container, and development-tooling work; no new protocol behavior was found
  in this head sample.

## Batch disposition

- Exact patch reviews in this slice: two new ActivityPods commits and one
  Streams commit. ActivityPods image compression is existing coverage and is
  not counted as new.
- Pleroma Oban reindex scheduling is already implemented in canonical BE.
- New source changes: none. No FE or production deployment changes.
- The protected migration boundary remains untouched.
- Continue current-head refresh and patch review for the remaining matrix
  sources; keep screened, patch-reviewed, implemented, and qualified counts
  separate until the ledger is reconciled.
