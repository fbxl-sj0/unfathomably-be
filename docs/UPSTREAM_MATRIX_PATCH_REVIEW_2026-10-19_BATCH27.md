# Upstream Matrix Patch Review, 2026-10-19, Batch 27

## Scope

This batch checked current source heads and selected behavior patches for
Mobilizon, BookWyrm, and ForgeFed/Vervis. No runtime source change was
supported by the evidence. The matrix total remains 52 projects; prior batch
counts overlap and are not restated here.

## Mobilizon

- Official maintenance moved to Kaihuri in 2024. Current source head observed:
  `f2590486f6ee056f01fa05412a16f9a08c65357e` (2026-09-30 release prep).
- `b00757c22341e829270de39673cc4df52e7b1c20` increases the remote media
  downloader's request/receive timeouts and adds up to five retries with a
  three-second delay.
- `1bf5107a027066fddb4117c60fd5850c643ae2fb` has a title referring to missing
  picture URLs and federation timeouts, but its inspected diff changes
  dependency pins and a Mastodon actor fixture's `icon.url`/`image.url` to
  `null`; no production behavior change was present in that commit. Do not
  infer a runtime repair from the title.
- `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` removes database tables for
  TODO data but deliberately retains the actor's `todos_url`, because removing
  that ActivityPub property had broken federation. This is a useful reminder
  to preserve wire-level compatibility independently of local storage.
- Local comparison: the media-proxy preview HEAD request uses a 2-second
  default operation timeout, configurable but capped at 10 seconds, and
  failed-image handling returns a local placeholder. Mobilizon's longer
  retries are for its media downloader and would increase request latency and
  remote load if copied into this path. No current local timeout defect was
  established.

## BookWyrm

- Current head checked: `67adbe9d5a98f271975753a6f38fdc6624cda7bb`
  (2026-10-18).
- Exact selected diffs reviewed:
  - `7761705c78ecb3a961c9e00c7821943b4a679620` adds a distinct `rating` feed
    filter alongside written `review` filtering.
  - `5ed74d186990f34866295351c1ef0c001e2149a0` routes duplicate catalogue
    scans/merges to a named `dedupe` queue and reports that queue in the admin
    status view.
  - `67adbe9d5a98f271975753a6f38fdc6624cda7bb` records and displays who last
    edited catalogue records in the reviewed forms/series page.
- Local FE code has separate `rating` and `review` kinds in its Books
  presentation/discovery flow. This batch did not establish an equivalent
  per-user home-timeline filter gap or a need to change the existing
  presentation family.
- BookWyrm's supplied systemd and Docker worker configurations consume the new
  queue through the same worker process and concurrency setting. A queue name
  alone does not prove resource isolation. Local Oban's janitor cleanup worker
  currently uses the background queue (configured at 20 workers), while the
  slow queue is separately configured at 5; without queue saturation evidence,
  moving maintenance work would be speculative.

## ForgeFed and Vervis

- ForgeFed protocol repository head observed:
  `1d78dce2b483ba292fe7ee1de6732c0105f95914` (2026-05-03, documentation typo
  fix). No recent protocol behavior change was found at that head.
- Vervis reference implementation head observed:
  `08ce4d8018a88d85618cde70a524dc5a2b3bb567` (2025-06-18). The next visible
  commits include a 2025 person-projects collection and remote-comment edit
  handling; no newer implementation source was present to port.

## Batch disposition

- Current heads checked: Mobilizon, BookWyrm, ForgeFed, and Vervis.
- Exact patch review: selected Mobilizon and BookWyrm commits.
- Confirmed local defects: none.
- Runtime source changes: none.
- Tests/builds/deployments: none.
- Remaining: continue distinct matrix heads and patch-level review; reconcile
  unique project/head coverage before publishing an aggregate completion count.

## Primary references

- Mobilizon project and maintenance: <https://mobilizon.org/about/>
- Mobilizon source history: <https://framagit.org/kaihuri/mobilizon>
- Mobilizon remote media timeout commit: <https://framagit.org/kaihuri/mobilizon/-/commit/b00757c22341e829270de39673cc4df52e7b1c20>
- Mobilizon actor field compatibility commit: <https://framagit.org/kaihuri/mobilizon/-/commit/ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4>
- BookWyrm rating filter commit: <https://github.com/bookwyrm-social/bookwyrm/commit/7761705c78ecb3a961c9e00c7821943b4a679620>
- BookWyrm dedupe queue commit: <https://github.com/bookwyrm-social/bookwyrm/commit/5ed74d186990f34866295351c1ef0c001e2149a0>
- ForgeFed protocol history: <https://github.com/forgefed/forgefed/commits/main>
- Vervis source: <https://codeberg.org/ForgeFed/Vervis>
