# Current matrix head and legacy ledger reconciliation

Review date: 2026-10-24

## Separate audit lanes

The historical 1,412-row ledger and current repository-head patch review remain separate. This receipt does not combine their denominators or imply that screened subjects have all received patch-level review.

## Legacy ledger path and five-row slice

The canonical BE module is lib/pleroma/http/activitypub_document.ex. The earlier spelling lib/pleroma/http/activity_pub_document.ex was incorrect; the module is present at the corrected path and owns bounded ActivityPub document discovery, not inbound signature authentication or integrity-proof verification.

For the five deterministic ledger rows after data row 632:
- Row 653, Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f, remains open pending private block-sync endpoint, disclosure, migration, and runtime qualification.
- Row 715, Pixelfed c32642e686d1f6765bccb650d687d1c2b8a6a5c4, is closed as a scoped no-port; the peer place-membership cache has no local owner.
- Row 773, Pixelfed a4b4fb3a583c4de5f603fa03092d580336d208c3, remains open because this 305-file merge has not been fully decomposed and reviewed.
- Row 811, Pixelfed 227174bd626b2d9a766ca03d3b82b539305dfd76, is closed as a scoped no-port for Laravel's legacy morph alias; the separate native typed-owner audit remains open.
- Row 1082, Fedify e12efd6328281ae40169d25cc63bfa0a41cdd10c, is closed as test-infrastructure-only; its broader matrix/page inventory is a distinct task.

The legacy cursor is not represented as five newly closed rows. The next deterministic open cursor recorded by the prior slice is data row 1344; its Ghost lockfile disposition already has a separate receipt.

## Current-head refresh

The canonical snapshot UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv contains 53 refs across 52 projects. 52 refs have current-head corroboration; the SourceHut microblog.pub ref is unresolved and is not counted as confirmed. Seven refs advanced since the snapshot:
- Bonfire 72e45a2c5e8602558b2d807479b7a34fd401e999: changelog-only.
- BookWyrm 3277c68e76d4c5a14ae94b2bd55bab8faa7ba784: Pillow development dependency bump only; no matching BE/FE runtime use established.
- Discourse eafa0d1225af9f7a1f1d077a807d055c86ce8b9d: exact scoped review already recorded.
- Forgejo 97c11f050875e04329a0abcac5ef70cf31e2d7c2: empty commit-status input guard; no corresponding local repository-status query owner established.
- Lemmy 9b9e1dfad183994a814ab6bf4cc2d2badc7b057a: exact scoped review already recorded.
- Misskey 61faa2dbcc29dd81f4892178c222a66bc837d089: changelog-template-only.
- Fedify 4648c04e91cb2911fb5dc740c887476d11db6f9c: 2.4.5 release series reviewed for source-bearing changes; no direct port for Fedify-specific runtime, storage, or transport mechanisms.

The Fedify favicon SSRF lesson exposed a local gap: scrape_favicon/1 fetched remote instance HTML without the public-only destination guard, although NodeInfo fetches already used it. The canonical BE now sets public_only: true for that HTML fetch. The existing mock test now asserts this option. No protocol behavior or remote actor trust was changed.

Focused qualification: FAIL: mix test test/pleroma/instances/instance_test.exs (exit 1)
No FE changes were indicated. No production nodes or protected block-sync migration were changed. Remaining work includes the unresolved microblog.pub head, receipt-to-head joins for all refs, the open historical rows above, and the separate full matrix review.

<!-- end of current matrix reconciliation -->
## Qualification environment follow-up

The focused mix test exited nonzero before ExUnit cases ran. The first attempt was blocked by the locally installed plug_crypto not matching the locked dependency; a targeted `mix deps.get plug_crypto` restored the locked 2.2.1 dependency. A temporary `subst R:` mapping removed spaces from the checkout path without copying the repository, and adding Git Bash's `usr/bin` to this process's PATH supplied `uname`. Those changes got past Erlang.mk platform detection and compiled `gun`, but Windows then failed compiling `majic` because its C source includes POSIX-only `arpa/inet.h`. WSL is not installed, and it was not installed for this test. No duplicate source tree or dependency-wide refresh was made. ExUnit cases did not run; the behavior remains unqualified, not a failing behavior test.
