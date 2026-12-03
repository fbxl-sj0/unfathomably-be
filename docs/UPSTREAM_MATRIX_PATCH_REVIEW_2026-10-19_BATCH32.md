# Upstream matrix patch review: batch 32

Date: 2026-10-19

This batch reviews fresh PyFedi and Mitra changes, plus the current heads of
XWiki ActivityPub and Sharkey. It follows the existing matrix ledger and does
not change the reconciled project inventory.

## PyFedi

Current head: [`7ea23e4f5670f1b842c11482d46464fdb7f43664`](https://codeberg.org/rimu/pyfedi/commit/7ea23e4f5670f1b842c11482d46464fdb7f43664),
2026-10-19. The head is environment-variable documentation. The reviewed
near-head changes include:

- [`e4f0630202d06551c39a0bca882eedc4dfd3c54c`](https://codeberg.org/rimu/pyfedi/commit/e4f0630202d06551c39a0bca882eedc4dfd3c54c)
  replaces the legacy SQLAlchemy `Tag.query` access with the session query API.
  This is a framework-version compatibility fix, not portable to our Ecto
  persistence layer.
- [`3ec931125fc8a246d6660966803524716542444a`](https://codeberg.org/rimu/pyfedi/commit/3ec931125fc8a246d6660966803524716542444a)
  validates the shape of a remote `federated_instances` response before
  traversing it, skips malformed peer data with a warning, and corrects the
  deduplication key to the discovered domain. This defensive pattern is
  applicable in principle, but the relevant guard and domain-key behavior are
  already recorded as implemented in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH17.md`; the current
  federated-target catalog is not this instance-crawler pipeline. No duplicate
  patch was made.
- [`75ddce962725cb375029e5f547a22e3c8710018b`](https://codeberg.org/rimu/pyfedi/commit/75ddce962725cb375029e5f547a22e3c8710018b)
  retries a local instance-list build after the configured remote list fails.
  Unfathomably has no corresponding fediverse.observer-backed instance chooser
  to repair.
- [`cc54d797a0318019121466138a24db0bbb398d10`](https://codeberg.org/rimu/pyfedi/commit/cc54d797a0318019121466138a24db0bbb398d10)
  changes Markdown code-block extraction so indented lines inside fenced code
  stay inside the fence, with focused regression cases. Its Python parser path
  is distinct from our Markdown pipeline, and this commit alone provides no
  evidence of a corresponding local rendering defect.

## Mitra

Current head:
[`10c06f787a4ebe5574985d8c09c76fd3b0221941`](https://codeberg.org/silverpill/mitra/commit/10c06f787a4ebe5574985d8c09c76fd3b0221941),
2026-10-16. The newest change conditionally reports `mastodon` as the NodeInfo
software name to Gitea clients because their ForgeFed NodeInfo validator rejects
other names. It is a peer-specific compatibility workaround that falsifies the
server's software identity. We should not copy it without a demonstrated
Unfathomably/Forgejo interoperability failure and a truthful protocol-level
solution.

The earlier
[`41abffc6f5fa11f1598026530d652f89e6d372c7`](https://codeberg.org/silverpill/mitra/commit/41abffc6f5fa11f1598026530d652f89e6d372c7)
reconciles stored profile post counts with the post table using a one-time SQL
migration and supplies a drift-detection query. This is a useful operational
pattern, but our counters have different ownership and visibility semantics;
no evidence in this commit justifies rewriting them or adding a broad count
migration here.

## XWiki ActivityPub

Current upstream head observed in the official commit feed:
[`808ff9cc4af29b4e298eee8ee152da7c373e66f5`](https://github.com/xwiki-contrib/application-activitypub/commit/808ff9cc4af29b4e298eee8ee152da7c373e66f5),
2026-09-24, release preparation for 1.7.12. This head contains no new
federation behavior to port. The 1.7.12 release announcement says Mastodon
following and messaging interoperability was restored; that is useful
compatibility evidence, not a code change for this backend.

## Sharkey

Current head:
[`752a392d3b0fc1d98d1909864e1520f5ac0935af`](https://activitypub.software/TransFem-org/Sharkey/-/commit/752a392d3b0fc1d98d1909864e1520f5ac0935af),
2026-10-14. The change updates Node.js version references and has no
ActivityPub behavior to port.

## Result

No runtime source or product changelog changes were justified by these
patches. The PyFedi defensive-JSON lesson is already implemented in the
appropriate local crawler path; the remaining changes are framework-specific,
maintenance-only, or would make protocol metadata misleading. No tests, builds,
or deployment were performed for this documentation-only audit batch.
