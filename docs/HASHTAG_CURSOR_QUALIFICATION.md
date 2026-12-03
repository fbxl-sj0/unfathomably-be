# Hashtag cursor qualification

Pixelfed commit 4420e5b8030434d490fae692437b5eb258342598 fixes a fixture
that changed a status timestamp while the discover endpoint actually ordered by
the hashtag join row timestamp. The transferable rule is to control the key the
query really uses, not to copy that foreign schema into our timeline.

Native hashtags_objects stores membership as the composite hashtag/object key,
without a creation timestamp. Both indexed membership and legacy object.data.tag
membership filter the Activity query. Pagination uses the activity ID for page
order and max_id/min_id/since_id bounds. Object primary keys, publication dates,
and membership insertion order must not become alternative ordering clocks.

HashtagCursorContractTest runs ten independent API cases for each configured
membership mode. The shared fixture deliberately reverses object/publication
order relative to activity delivery. Tests walk adjacent older/newer pages,
exercise overlapping/required/excluded tags, and rebuild membership rows in
reverse order while keeping activity cursors unchanged. No sleeps or wall-clock
spacing are used to manufacture the expected order.

These are private SQL-backed API tests, not production posts or a foreign-server
wire exchange. Registered tag follow/list API tests are retained alongside them.
The hashtag post-timeline query and frontend artifact need no changes. The
neighboring followed-tag list has a separate cursor contract, documented below.

## Followed-tag listing

The followed-tag list uses hashtag IDs, not activity IDs or follow-row IDs.
Its reusable query helper defaults to descending tag IDs for nonpaginated
callers. The controller drops that inherited order before keyset pagination:
min_id needs the adjacent ascending window before normalizing display order.
max_id and since_id keep their separate older-window and latest-window meaning.
The generic pagination helper and nonpaginated listing order are unchanged.

Eight additional SQL-backed endpoint cases cover these bounds, reversed follow
insertion, empty pages and navigation through the actual previous Link header.
The unmodified controller failed all four newer-window cases and rejected the
documented since_id parameter; three control cases passed. The repair must
preserve those controls while fixing ordering and validation. Mastodon documents
all three internal cursor parameters at https://docs.joinmastodon.org/methods/followed_tags/.

<!-- end of HASHTAG_CURSOR_QUALIFICATION.md -->
