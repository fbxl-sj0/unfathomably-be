# Route-import adaptation and small peer dispositions

This checkpoint uses the existing frozen committer window:
2026-09-22T13:59:07Z inclusive through 2026-10-01T00:00:00Z exclusive.
It does not finish the broader matrix audit.

## Implemented frontend improvements

Two changes in Wanderer's
[`a93566bc` release aggregate](https://github.com/open-wanderer/wanderer/commit/a93566bcd055e5a0a2c2a849cad2f6544fb8f579)
led to checks of our native route-upload workflow:
[finite coordinate/radius validation](https://github.com/open-wanderer/wanderer/pull/1259)
and [avoiding repeated track-array allocations](https://github.com/open-wanderer/wanderer/pull/1267).
The selected release hunks agree with the captured primary pull-request diffs.

Our GPX parser already retains valid zero coordinates and geographic boundaries;
new regressions preserve that behavior. We did not add an unsupported nearby
search API or claim that existing coordinate handling was a new feature.

The review exposed three local defects in `route-file-metadata.ts`:
- A blank KML altitude was converted to zero, inventing a descent to sea level
  and a subsequent climb. Missing altitude now stays unknown.
- Input above the point budget could produce prefix-only metadata. GPX, TCX
  and KML extraction now share a work budget, including invalid input points,
  and decline automatic metadata rather than describe only part of the file.
- Preserving every segment endpoint could exceed the advertised 2,000-point
  preview limit. Sampling now reserves both endpoints of selected segments,
  distributes the remaining budget, and selects disconnected segments across
  the file rather than joining separate walks or showing only its beginning.

Dense preview construction visits only the selected preview points instead of
allocating intermediate arrays over every track point. The original file is
not rewritten, uploaded, reverse-geocoded or otherwise transmitted by metadata
extraction. Existing upload MIME normalization and XML-entity rejection remain.

Qualification used Node 26.10.0 and locked Yarn 4.17.0. All 23 focused route-import
and map tests passed, including zero/boundary coordinates, malformed inputs,
missing KML elevation, oversize files, dense previews and disconnected segments.
Strict zero-warning ESLint passed for the changed source and test; the full
TypeScript check passed. Build and live deployment evidence are recorded
separately in the operator checkpoint, not inferred from those test results.

## Exact review boundaries

The Wanderer aggregate contains 305 file-diff blocks. The two selected runtime
blocks and their pull-request test changes were reviewed for this adaptation;
the other aggregate blocks remain unreviewed. The ledger therefore retains an
open aggregate-review disposition, not a claim that a 1.46 MB release diff has
been completely reviewed. Its retained primary SHA-256 is
`15184250cfa11bfc0fe27f319cfa17cf9b152cec9f34ace0aa32da8c81d0efdb`.

[Loops `a557b692`](https://github.com/joinloops/loops-server/commit/a557b6921dc91d478576004aeec2cf81b2fdbdc9)
changes its contribution policy only. Its complete captured patch was reviewed;
there is no runtime behavior to import, and no upstream submission is proposed.

[Hubzilla `1fbed78d`](https://framagit.org/hubzilla/core/-/commit/1fbed78dee9223f2e6133b72740f8374790f6b10)
filters deleted Zot6 hub locations during Libzot refresh. Its complete captured
patch was reviewed. This checkpoint does not add a Zot6 transport or port its
hub-location query into our ActivityPub, Nostr, ATProto or diaspora* paths.

Iceshrimp.NET's `926fcde900703d2f747ed92cfef9e9bbf1ba835b` and
`563bbdf3b4e43d2f9c13bd623bcf9bbe737f5d1a` have captured primary commit metadata,
but both direct patch requests currently return a sign-in page. The rejected
HTML responses are retained with an explicit response filename, not treated as
valid diffs. Their patch reviews and potential local adaptations remain open;
commit subjects alone are not implementation evidence.

## Continuity correction

Pleroma's ten rows were already `local_adaptation_qualified`, with existing
CAPTCHA/BSD evidence. A stale continuation suggestion incorrectly selected
them as new work. The guarded ledger writer stopped before changing any row
or changelog; the redundant draft was withdrawn and no additional progress
was counted. Seven existing CAPTCHA tests were re-qualified after retaining
and refreshing an identified July fixture in the isolated build. Canonical
BE and both live nodes already had the newer test and installation guidance.

Future selection must use actual ledger dispositions and retained prior review
notes, not project totals or a continuation summary's suggested next batch.
The complete matrix now has 142 explicit dispositions: 100 closed, 42 open,
and 1,270 unreconciled or unreviewed rows out of 1,412. These are review
dispositions, not a count of implemented features. The remaining matrix work,
full lint cleanup, dependency/vendored-security review and all-page ten-minute
browser/backend soak are still unfinished.

<!-- end of UPSTREAM_MATRIX_ROUTE_IMPORT_2026-10-02.md -->
