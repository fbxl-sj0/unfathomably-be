# Mastodon hashtag timeline cursor review

Commit `9d7ab532917765467208d3dd9768fe2c70c9f4ea` constrains the
`statuses_tags.status_id` relation with the incoming timeline cursor when
building an `any[]` tag feed. This avoids scanning matching tags outside the
requested page in Mastodon's schema, where the status ID is the cursor key.

Unfathomably uses different identities at the boundary: pagination advances
by `Activity.id`, while tag membership is attached to `Object.id`; the public
query filters activity rows through a tagged-object-ID subquery. A late Create
can reference an older object, so copying the cursor comparison onto object IDs
would change pagination results and can cause omissions or duplicates.

Disposition: no direct patch. The query shape may still have a performance
opportunity, but it requires an activity-ID-aware SQL plan and evidence from
representative query plans before mutation. No tests, benchmark, or migration
was run for this review.

Source: [Mastodon commit](https://github.com/mastodon/mastodon/commit/9d7ab532917765467208d3dd9768fe2c70c9f4ea).
