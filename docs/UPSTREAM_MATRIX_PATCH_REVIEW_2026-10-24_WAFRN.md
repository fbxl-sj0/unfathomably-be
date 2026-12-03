# WAFRN current-head review

Review date: 2026-10-24

Repository: [wafrn/wafrn](https://codeberg.org/wafrn/wafrn)

The current `main` head remains `eb538e20402244b9335f6548369cb658d8beb9da`,
merged on 2026-10-21 from PR #867. The review focused on its ActivityPub poll,
thread, and search behavior rather than unrelated UI churn.

## Disposition

- Poll vote handling distinguishes `Answer` activities from ordinary replies.
  WAFRN also rejects body-bearing `Note` replies as votes. Unfathomably already
  has that guard, so no duplicate patch was needed.
- WAFRN synthesizes a generic message-shaped placeholder for an inaccessible
  reply parent. Our receiver preserves the original `inReplyTo`, and the FE
  renders a neutral tombstone when the parent is unavailable. This preserves
  thread context without fabricating a message object, so the WAFRN approach
  should not be copied.
- WAFRN's public-only PGroonga index and broken-index checks are specific to its
  PostgreSQL extension and search layout. Unfathomably uses Meilisearch, applies
  visibility/indexability filtering, and already has a search backend health
  worker; no PGroonga-specific code applies.
- Delayed poll-update scheduling is likewise coupled to WAFRN's queue and poll
  storage model. No missing interoperable behavior was demonstrated by this
  patch review.

Relevant upstream references:

- [PR #867 merge](https://codeberg.org/wafrn/wafrn/commit/eb538e20402244b9335f6548369cb658d8beb9da)
- [Poll wire-format change](https://codeberg.org/wafrn/wafrn/commit/5214823f01a9a885365cae7fd7ec5d1d94886c49.diff)
- [Poll vote validation](https://codeberg.org/wafrn/wafrn/commit/8bf07e132d4d3ceaf0dea4d402f831dc739155cc.diff)
- [Inaccessible-parent thread behavior](https://codeberg.org/wafrn/wafrn/commit/78873ce62931f935264b2d9b60fd950ebe01eeb9.diff)
- [Visibility-scoped search index](https://codeberg.org/wafrn/wafrn/commit/ef2d2a2bd618359f330a1ac47ca702ac6c6ce591.diff)

No additional BE or FE source changes resulted from this review.
