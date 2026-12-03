# Unfathomably BE upstream matrix review

## 2026-10-24 freshness delta

This receipt records current-head checks made after the saved matrix snapshot
`UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv`. It is a current-patch
review note, not a modification to the historical ledger or either protected
matrix CSV. Historical PieFed gallery row 635 remains separate and untouched.

The exact current-head receipt join remains 47/53 pending a full receipt-to-head
reconciliation. This follow-up confirms one previously unavailable ref from
SourceHut's public RSS feed; the aggregate count is not changed without joining
all refs consistently.

## Reviewed updates with no direct runtime port

- Bonfire `0918164c1d1c36a1ed14610e22429965162df024`: release/configuration,
  dependency source ordering, version/lockfile, translations, and tests. The
  database settings and Mix dependency handling are host/build-specific; no
  ActivityPub behavior change was identified for this codebase.
- BookWyrm `3277c68e76d4c5a14ae94b2bd55bab8faa7ba784`: Pillow dependency
  update only. No compatible dependency change follows from this commit alone.
- Discourse `568a006ad8f5d8ae59af64edbd33a151d36fdbde`: test-server shutdown
  waits for its thread. This improves test cleanup but has no matching BE/FE
  runtime lifecycle to port.
- Misskey `61faa2dbcc29dd81f4892178c222a66bc837d089`: unreleased changelog
  template only.
- Hollo `d94cffa436e66325e27d72425dd98645c33aa3b1`: `file-type` dependency
  update only; no specific compatible code change was identified.
- Forgejo `97c11f050875e04329a0abcac5ef70cf31e2d7c2`: returns early for an
  empty commit-status lookup input and adds focused tests. This is a sound
  defensive guard, but the affected Forgejo query has no equivalent local
  operation established by this review. No speculative helper was added.
- Forgejo `4a6d6250a36a1cc3b8157dee33d469ee4556892a` and
  `755069df26b261055174a242462ce90cd1260fa2`: editor dependency and readonly
  frontend configuration maintenance, respectively; no direct federation
  behavior port identified.

## Security analogue checked: BookWyrm reading-progress IDOR

BookWyrm's GHSA-4p9p-pq58-9cvp describes an authenticated user editing another
reader's `ReadThrough` row by supplying its predictable numeric ID. The fixed
BookWyrm query scopes the row by both `request.user` and the supplied ID.

Unfathomably's book-shelf path does not accept a caller-owned entry ID as the
authorization boundary. `BookShelfEntry.put/2` derives `user_id` from the
authenticated user, and reads, updates, and removals are scoped by that user
and book URI. The existing
`test/pleroma/book_shelf_entry_ownership_test.exs` specifically proves forged
`id` and `user_id` fields cannot overwrite or remove another user's progress.
No repair was needed.

References: [BookWyrm security advisory](https://github.com/advisories/GHSA-4p9p-pq58-9cvp),
[vulnerable BookWyrm implementation](https://github.com/bookwyrm-social/bookwyrm/blob/v0.9.1/bookwyrm/views/status.py),
[fixed BookWyrm implementation](https://github.com/bookwyrm-social/bookwyrm/blob/main/bookwyrm/views/status.py).

## Other official-host tips checked

The following latest tips are at or before the saved 2026-10-23 18:36:04 UTC
snapshot, so they do not add new rows to this freshness delta:

- Flohmarkt `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10).
- PieFed `be8dac4cbd613f1371202386dfaa9b59c3bdc1cb` (2026-10-22).
- snac2 `9dfdbe0c0afce61dc96d224265516640e9e510d7` (2026-10-22).
- GoToSocial `4c6e0a72e1` (mirror tip dated 2026-10-23 17:56 UTC).
- Hubzilla `95a57660bf2a51077140b067067ac32973dee9c9` (2026-10-20).
- Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e` (2026-09-30).
- Gancio `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f` (2026-10-22).
- Iceshrimp.NET `24b98730cc438e849e4749c9eac4443c39fd7505` (2026-10-23 01:26
  +02:00).
- Funkwhale `69b1926972a9719940a3523f44ad521bb2ff7911` (2026-10-22).

## Still open

- SourceHut microblog.pub's HTML log still returns HTTP 418, but its official
  public `v2/rss.xml` feed now verifies the current `v2` head as
  `9c8693ea555d6363c8e56798df640489fa6b4f44`, dated 2023-07-14. The exact
  commit already has a patch-level receipt; no newer commit is available to
  review. This closes the ref-freshness gap without changing the protected CSV
  or claiming a new patch review.
- The Pixelfed notification path now has a verified winner-only side-effect
  boundary and exact unique-constraint conflict classification, with a
  regression for unrelated insert failures. Keep this item open pending an
  OTP 28 focused test run; the available CT133 OTP 27 environment fails in
  Elixir's type checker on the checked-in OTP 28 vendor BEAMs before ExUnit.
- No tests, build, deployment, or runtime qualification were performed in
  this freshness-only pass.
