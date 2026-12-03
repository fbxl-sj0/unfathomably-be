# Native API/UI review: WordPress ActivityPub C2S authority

Date: 2026-10-23

Candidate: Automattic/wordpress-activitypub@24b06ea28bbee89a460b7d52664b381d718997ff

Upstream diff SHA256: b5f73657b00a1251175f67e89d9714e5b8ee1be2a1574724fcd37bb14f6ca304

## Local comparison

The upstream change checks the authenticated WordPress user's capabilities in ActivityPub outbox write handlers. Native Pleroma has no site/blog actor with the same permission model. Its applicable boundary is the authenticated local C2S account and the persisted object or collection actually changed.

Current BE contracts cover local Add and Remove collection ownership, explicit local group moderator policy, C2S Delete and Update authority, denied-write rollback, and Undo against the original saved activity actor. The current implementation has no shared-host ownership shortcut for local writes. Own-reply removal, authorized group moderation, and remote compatibility acknowledgements remain covered controls.

No new product source change was justified in this revalidation. The existing source implementation was qualified against the exact current BE capture.

## Current-source qualification

- Refreshed source capture: 3,598 files, 54,033,159 source bytes, archive SHA256 2159890a06dd124d846c0a6943095278df1722dfd302345df4d5ecd046e9e14d.
- The selected shared group_cursor_scope_test.exs is included at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d.
- Formatting passed for the 30-case local root/C2S contract, the 32-case Update authority contract, and the selected shared test.
- The scoped Mix run passed 62 tests: 30 local root/C2S cases and 32 Update authority cases. The empty exit-time ExUnit summary is documented by test/test_helper.exs.
- The full captured-source manifest passed before and after qualification.

The runner used OTP 29.0.3 while the project pins OTP 29.1.1, with Elixir/Mix 1.20.1 and PostgreSQL 16.15. Existing compiler warnings and missing optional timezone data were recorded. The Mix command and formatter both returned 0. The outer wrapper returned 2 because its final comment was attached to the shell exit command; the direct test and formatter statuses remain 0. A prior attempt that stopped during fast_html compilation through a read-only dependency mount did not reach ExUnit and is excluded.

## Disposition

This exact row is current-source scoped-qualified, with consolidated release qualification and deployment still pending. This evidence does not claim full route/browser or HA release qualification.

Receipt: r5-c2s-authority-qualification-receipt.json in the task capture directory.