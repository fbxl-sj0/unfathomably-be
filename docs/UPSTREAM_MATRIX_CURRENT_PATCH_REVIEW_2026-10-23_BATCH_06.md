# Current Matrix Patch Review, Batch 06

- Review date: 2026-10-23
- Baseline snapshot: `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv` (54 configured refs).
- This is a dated patch review, not a claim that these are still the current heads. The provider refresh started after the snapshot was confirmed live, later exited, and yielded no captured output or new snapshot file. Current-head reconciliation remains open.
- The baseline had provider API evidence for 53 refs. FediGroups was represented by an official repository listing captured several days earlier, so its ref is provisional rather than live-verified.
- Nine unique newly advanced commits were reviewed below. Loops `0d2a881e459327ff5d551850ec55664e29717982` matched the previously reviewed SHA and is not counted again.

| Project and exact commit | Patch disposition |
| --- | --- |
| Discourse `faab522135f5b4a25818a9f5c14838aa240c9226` | House-ad category selection and route-field handling in the Discourse ad plugin. This is a platform-specific admin-ad workflow, with no matching Unfathomably feature to repair. |
| dokieli `a7b2c21f3a12e630c1a38a2c83387669418bbd47` | Renames a profile-edit form field so dokieli's sanitizer preserves it. No equivalent sanitized generated profile form was identified locally. |
| Forgejo `b021976fb1a87ec18543c3a5586ecfabcc1c06e7` | Raises the repository's Node engine floor to 22.18.0 for native TypeScript execution. The FE pins Node 26.12.1; the BE is Elixir, so this does not call for a product change. |
| Manyfold `fb51c47f09d050380f64185843f4a46764e524e0` | Uses Alpine edge/testing's packaged F3D instead of downloading a project-built APK. This is container packaging specific and has no local counterpart. |
| Misskey `fbd637afce6321294c3fcc289adad622c0722780` | Updates Misskey's `sanitize-html` dependency and removes an unused lockfile dependency. Neither BE nor FE declares `sanitize-html`; FE's `deepmerge` occurrence is lockfile-only, not a direct dependency. Do not hand-delete a transitive lock entry without identifying its owner. |
| WordPress ActivityPub `ff52d8db8dab4c2227b4b031ed0375f5e4073999` | Aligns buttons and shows a non-action placeholder for unsupported reactions in WordPress's Fediverse Reactions block. No equivalent non-action reaction control exists in the native status actions, so no UI transplant is justified. |
| Hollo `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081` | Replaces a Node HTTP server with `srvx`, streams forwarded request bodies, preserves Host for signature verification, and coordinates startup/shutdown. The BE uses Plug/Cowboy and already configures a parser length bound plus a digest body reader. This commit alone does not establish a local buffering, signature, or shutdown defect that warrants a framework rewrite. |
| NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87` | Keeps stored image dimensions consistent when EXIF rewriting fails. The BE upload path has no equivalent in-place EXIF transpose/rewrite operation, so there is no corresponding failure branch to patch. |
| Sharkey `752a392d3b0fc1d98d1909864e1520f5ac0935af` | Updates its dev container to Node 26.11.1 and pnpm 11.17.0 and advances Node type definitions. The FE's pinned Node 26.12.1 is newer; this does not improve the runtime we ship. |

## Result and remaining work

- Actionable product changes from these nine patches: 0.
- No BE/FE source, product changelog, test, build, or deployment changed in this batch. The BE parser comparison is a bounded counterpart check, not a full HTTP streaming qualification.
- Keep the two audit lanes separate. The latest canonical legacy-ledger status is 1,384 dispositioned / 28 open-revalidation / 1,412 total; this current-head batch does not change that tally.
- The saved 54-ref snapshot is not a substitute for a fresh matrix-head capture. The previous provider refresh's output was lost and no durable result was written. Next, capture a fresh provider result to a durable artifact, reconcile exact SHAs against prior receipts, and review only newly advanced commits. Do not count FediGroups as live-ref verified until its current ref is obtained from an authoritative source.

## Primary patch sources

- Discourse: <https://github.com/discourse/discourse/commit/faab522135f5b4a25818a9f5c14838aa240c9226.patch>
- dokieli: <https://github.com/dokieli/dokieli/commit/a7b2c21f3a12e630c1a38a2c83387669418bbd47.patch>
- Forgejo: <https://codeberg.org/forgejo/forgejo/compare/42a83c357cbd5551e0cd99c12da1acf8298619c9...b021976fb1a87ec18543c3a5586ecfabcc1c06e7.diff>
- Manyfold: <https://github.com/manyfold3d/manyfold/commit/fb51c47f09d050380f64185843f4a46764e524e0.patch>
- Misskey: <https://github.com/misskey-dev/misskey/commit/fbd637afce6321294c3fcc289adad622c0722780.patch>
- WordPress ActivityPub: <https://github.com/Automattic/wordpress-activitypub/commit/ff52d8db8dab4c2227b4b031ed0375f5e4073999.patch>
- Hollo: <https://github.com/fedify-dev/hollo/commit/e1523e6f9971b35dbff27017fb4d8a2bfc9b1081.patch>
- NeoDB: <https://github.com/neodb-social/neodb/commit/3cee2101a0cbef4c9b66920cf39df91519db3c87.patch>
- Sharkey: <https://activitypub.software/TransFem-org/Sharkey/-/commit/752a392d3b0fc1d98d1909864e1520f5ac0935af>
