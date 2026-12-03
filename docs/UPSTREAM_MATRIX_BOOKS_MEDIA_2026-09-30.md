# Books and media peer-commit checkpoint, 2026-09-30

This checkpoint is part of the ongoing recent-commit federation-matrix audit,
not a claim that every commit in the matrix has received patch-level review.

## BookWyrm

- The recent malformed-ISBN data-quality work prompted a check of received
  reading objects. Native book creation already validates ISBN checksums, but
  reading discovery passed remote ISBN text straight through to the UI.
- Reading discovery now uses the shared ISBN validator and excludes malformed
  values. It does not alter the signed remote object or suppress the book.
- Work/edition distinction was addressed in the earlier catalogue batch. A
  remote duplicate-merge workflow is still a separate product decision.

## Pixelfed

- Private-follow backfill: the existing outbox worker requires an accepted
  following relationship before fetching. Remote collection item IDs are
  constrained to the actor origin.
- Pinned content: the activity query applies viewer visibility before pinned
  filtering. Boost rendering also checks the underlying object for the viewer.
- Quote-target deletion: the existing bounded worker revokes authorizations
  after tombstoning the target.
- FEP-070c BlockSync is new and opt-in upstream. Importing remote block lists
  here would disclose moderation state and needs a separate privacy and trust
  design, not an automatic compatibility toggle.
- NodeInfo cooldown versus delivery backoff remains open for a focused review.
  This checkpoint does not claim equivalent behavior.

## Other peers

- Manyfold's recent ActiveJob uniqueness dependency swap is Ruby-specific;
  Unfathomably already uses Oban uniqueness for its relevant queues.
- GoToSocial's authoritative source is now Codeberg. Its current API response
  did not honor the requested date bound, so the dates must be filtered locally.
- PeerTube's authoritative Framagit develop branch had no commits in the
  September 23-30 window; its latest returned commit was September 16.

## NeoDB

- Commit 61cc6d7169 stops repeatedly retrying remote records whose URI cannot
  fit its database columns. Unfathomably stores object and activity IDs in
  JSONB, but both tables still have unique B-tree expression indexes over the
  full ID; PostgreSQL limits one B-tree entry to roughly one third of a page.
- Object creation and activity changesets now reject IDs above 2,048 bytes as
  validation errors before insertion. The bound leaves room for index tuple
  overhead on standard 8 KiB PostgreSQL pages. No signed payload is rewritten.
- Arbitrarily long ActivityPub IDs would require a separate hash-index and
  lookup migration. This patch does not claim to support them or to bound all
  optional remote URL fields.

<!-- end of UPSTREAM_MATRIX_BOOKS_MEDIA_2026-09-30.md -->
