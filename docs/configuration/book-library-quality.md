# Native book library quality audit

Operators can inspect legacy shelf metadata and cached Book, Edition or Work
ISBNs without modifying libraries or contacting remote catalogue providers:

```sh
MIX_ENV=prod mix pleroma.books.audit --limit 100 --after-id 0 --json
```

Continue with the returned `next_cursor` while `has_more` is true. Limits are
1 through 500 entries; both indexed database queries have a five-second timeout.
The task checks only objects already cached for the selected library entries.
Open Library metadata-only entries without cached ActivityPub objects are valid.

Problem fields identify invalid checksums, malformed types and oversized ISBN
values. Duplicate candidates equate valid ISBN-10 and ISBN-13 representations,
but compare only one reader within the current page. They are not a complete
catalogue-wide duplicate scan. Different remote URIs can describe legitimate
editions or metadata disagreements, so review candidates instead of merging
remote identities or private progress automatically.

Reports contain entry IDs and field names, not titles, reading state, usernames
or book URLs. The command runs with the operator's existing database privileges;
there is no anonymous or ordinary-user HTTP endpoint for private library data.
It creates no posts, notifications, follow relationships or repair jobs.

This implements BookWyrm's separation of problem-data diagnosis from destructive
duplicate merging without copying its Django/Celery scheduling architecture.
Existing shelf updates already validate and sanitize ISBN metadata; the audit
makes dormant legacy values visible before the next shelf update.

<!-- end of book-library-quality.md -->
