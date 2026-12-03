# Native account ordering and hashtag identity comparison

## Peer changes

- Pixelfed `2185a8ed831a6e73284712306a3eca5e31914448` keys hashtag
  creation on the canonical name rather than a slug shared by distinct names.
- Pixelfed `c18a76f4dab169307ee0720829fdb1eb784fac38` uses a reverse
  sorted-set cursor consistently for DM mutual contacts and versions its cache.

## Native result

Native hashtag storage already keys both scalar and batch creation on the
canonical name. It does not transliterate a separate unique slug. Preserve this
behavior rather than transplanting a slug collision loop. New tests cover
distinct names, case/whitespace normalization, accented names, malformed optional
metadata and two independent PostgreSQL connections resolving shared identities.

Normalized batches now sort names before acquiring unique-index locks. Otherwise
overlapping multi-row inserts arriving in opposite orders could wait on each
other. The concurrent batch test deliberately reverses one writer's input; it
does not merely run the same ordered batch twice on a shared sandbox connection.

Native familiar followers are a different intersection: the viewer's following
accounts that follow the viewed profile, subject to hidden-follow policy. They
are not Pixelfed's reciprocal DM suggestions and do not use its Redis sorted-set
cache. Tests must not equate these workflows or claim a Redis cache repair.

The applicable defect was unordered offset pagination. `User.Query.paginate/3`
now adds descending account ID order only when no caller order exists. Explicit
sorts and their tie-breakers remain unchanged. Following/follower queries retain
their existing accepted/active filters, including supported legacy criteria.

The first qualification run exposed a separate real defect: `is_active` was
silently ignored although follower callers already supplied it. The query
builder now handles both boolean values explicitly, without conflating account
activation with the separate approval/confirmation policy of `active`.

## Qualification boundary

Checkpoint `native-api-ui-138` records required case registration and actual
qualification results. The twelve account-query cases cover order, complete pages,
explicit sorts, schema queryables, follow state and live/private intersections.
The eight hashtag cases include two independent-writer tests, whose PostgreSQL
backend IDs must differ and whose committed test rows are cleaned up afterward.

These are not signed federation wire tests, stable keyset pagination proofs,
concurrent cursor snapshot guarantees, complete DM discovery UX, representative
large-database plans, full release qualification or deployment.

<!-- end of UPSTREAM_MATRIX_NATIVE_ACCOUNT_TAG_ORDERING_2026-10-06.md -->
