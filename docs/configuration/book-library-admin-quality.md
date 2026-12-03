# Book library checks and local corrections

Administrators can use **Database cleanup**, then **Book library checks**, to
inspect a batch without using SQL or a shell. The control appears only when the
backend advertises `book_library_quality`. Opening the page does not scan.

**Inspect library** starts with 100 entries. **Next batch** uses the previous
opaque cursor. A failed next batch leaves the last report and cursor available
for retry. Nothing is fetched from remote catalogue servers, merged, removed,
posted or notified. The panel uses the site's configured theme.

Reports contain only entry IDs and diagnostic field names, not private titles,
book URLs or reading state. Matching ISBNs identify review candidates for the
same reader within that batch, not permission to merge editions or progress.
This is not a global duplicate catalogue search. ISBN equality does not prove
that two editions or their reading histories can safely be merged.

## Review and correct an entry

When the backend also advertises `book_library_corrections`, **Review details**
opens the selected local reader's entry. The ordinary themed fields edit its
local title, subtitle, author, ISBN, cover URL and publication-date label.
Clearing a field removes that local override. ISBN checksums are validated;
cover URLs must be HTTP(S) without embedded credentials. The remote catalogue
link and any publisher-side ISBN problems remain visible for comparison.

**Save local details** changes only that entry's presentation. It preserves its
owner, book identity, shelf, progress and reading dates, does not rewrite cached
remote books, and creates no posts, notifications or federation work. A reader's
concurrent edit makes the save return a conflict. **Reload details** is required
before trying again; the form never silently overwrites a newer reading state.
Closing or changing accounts cancels pending requests.

## API

`GET /api/v1/pleroma/admin/book_library/quality?limit=100&after_id=0` requires
an active administrator with an `admin:read` OAuth scope. Moderators and ordinary
users cannot inspect other libraries. Responses are `private, no-store`.

The limit is 1 through 500. Resume with `next_cursor` unchanged as decimal text;
entry IDs and cursors are strings to preserve PostgreSQL bigint precision.
Invalid options return 400; temporary database failures return 503, not a false
empty report. Each of the two database queries has a five-second budget.

For shell operation and the diagnostic's bounds, see
[book-library-quality.md](book-library-quality.md). The new UI does not replace
those bounds or introduce automatic repair of ambiguous bibliographic identity.

`GET /api/v1/pleroma/admin/book_library/entries/:id` requires `admin:read`.
`PATCH` on the same path requires `admin:write` and a JSON object containing
`expected_revision` from the GET and `fields`, a nonempty object of the six
allowed presentation keys. A null or blank field removes that override.
Values are limited to 2,048 UTF-8 bytes, with NUL rejected because PostgreSQL
JSONB cannot store it. The entire presentation is limited to 16 KiB in its
stored JSONB text representation, not the smaller compact request encoding.
Only entries belonging to local readers can be corrected. Administrator state
is checked from the database rather than trusting a cached credential.

Both responses are `private, no-store`. The opaque revision hashes all stored
entry state, not only its second-precision `updated_at`. Saves use the same
per-reader/book advisory lock as ordinary library edits plus a locked entry row.
Stale revisions return 409, unsupported legacy metadata 422, and temporary
database failures 503. These controls do not authorize entry or edition merges.

Remote `isbn10` / `isbn_10` fields must contain a checksummed ISBN-10, and
`isbn13` / `isbn_13` must contain a checksummed ISBN-13 after removing separators.
A valid identifier stored in the wrong slot is reported and cannot supply a
duplicate-candidate key. The generic `isbn` override accepts either format.
Malformed remote fields remain visible for review; local corrections do not
rewrite their cached source object or silently combine editions.

<!-- end of book-library-admin-quality.md -->
