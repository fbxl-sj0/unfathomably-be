# Upstream matrix patch review, 2026-10-23, Batch BQ

This receipt tracks the live-head patch queue only. It is separate from the legacy commit ledger, whose last recorded status remains 1,403 dispositions, 9 open revalidations, 1,412 total; that ledger was not edited or advanced here.

Current matrix status advances from 49/54 to 51/54. Three references remain unresolved at patch level: Iceshrimp JS, WAFRN, and microblog.pub.

## Reconciled heads

- FediGroups: `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0`. The current `master` tip is a dependency/toolchain refresh with Rust cleanup, including boxed error storage and derived defaults. No ActivityPub behavior change or directly portable BE/FE fix was identified.
- Pleroma: `256c493ec6935ccc9994d4c3b1126cba779bce12` remains the current `develop` head. Its latest migration removes obsolete `activities_id_seq`, `chats_id_seq`, and `users_id_seq`. The canonical BE already has `20261023030000_delete_legacy_id_sequences.exs`, which drops the same sequences and recreates them on rollback. No duplicate migration was added.

## Remaining current-matrix work

- Iceshrimp JS: current `dev` head `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`. Public commit metadata shows a recent security series for eMudhra trust handling, admin permissions, image megapixel limits, CSP, RSS scheme validation, login privacy, rate limits, and related auth hardening. The forge exposes commit metadata but redirects historical contents and patch requests to sign-in, so those changes are not yet fully compared to BE/FE source.
- WAFRN: current `main` head `eb538e20402244b9335f6548369cb658d8beb9da`, including the 2026-10-02 preproduction merge. The available PR inventory shows extensive ActivityPub poll voting and custom AT Protocol poll, chat, and Bluemoji features. The ActivityPub vote path validates its Note shape, origin, poll state, blocks, and duplicate votes before scheduling updates. The Blacksky poll/chat pieces depend on ecosystem-specific lexicons/services and are not a small safe port. The full merge diff request stalled; this row remains open.
- microblog.pub: the canonical Sourcehut log returns HTTP 418. The GitHub mirror identifies itself as non-authoritative and its v2 atom feed stops at commit `9c8693ea555d6363c8e56798df640489fa6b4f44` on 2023-07-14. That is insufficient to certify the current Sourcehut head, so this row remains open.

## Changes made

No product source, FE/BE changelog, test, build, or deployment was changed in this batch. The sequence cleanup was already present in the canonical BE tree before this review. The historical ledger remains a separate task.