# Native API/UI review: Discourse root-post authorization

Date: 2026-10-23

Candidate: discourse/discourse@da06ac82b6d2d2ab9449835c58cee532216e279b

Upstream diff SHA256: f6d4b05cc3193261da4928a80ebe0e366d9abce4ef3d3d236a072bf71d77e285

Primary patch: https://github.com/discourse/discourse/commit/da06ac82b6d2d2ab9449835c58cee532216e279b

## Upstream behavior

The automation endpoint receives a post ID, resolves its topic, then authorizes the topic's first post before saving topic-level last-checked attribution. The regression creates a reply by another user and requires a forbidden response without changing either checked field.

## Native comparison

Pleroma does not have this Discourse automation route or last-checked field. The transferable security boundary is authorization against the persisted root object rather than against a reply supplied by the caller. Native ActivityPub Lock handling now derives authority from the stored root and current actor's actual ownership or group role. Owning a reply does not grant authority to lock the parent; explicit root owners and permitted local group moderators retain their intended authority.

The local root-authority contract includes direct regressions for reply-owner denial, unrelated same-host actors, valid root owners, and explicit group moderation. It also covers forged audience and stale or revoked moderator authority. This is a native security equivalent, not a claim that the Discourse automation feature exists locally.

## Current-source qualification

- The exact canonical source and test files match the r5 capture: `side_effects.ex` SHA256 `b5fd71eee72f5bf137b4b332f9d72e3afb07fbd8ea6ec00220f8781596229797`; `local_root_authority_contract_test.exs` SHA256 `ef1675e18b9c5bece8a4b300f9a510897c9e554d0950c5a04dedf46e4d3d93fe`.
- The selected shared group-cursor test remains in that capture at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`.
- The scoped run passed 30 root/C2S cases and 32 related Update-authority cases. Formatting passed for both contract files and the selected shared test. The 3,598-file source manifest passed before and after the run.
- Receipt: `E:\codex-state\unfathomably-be-neodb-scoped-20261023T160443Z-r5\r5-c2s-authority-qualification-receipt.json`, SHA256 `df3e094d733628e42b6121cb2991b3712dc20a2338bb4676cbf559b077a8f012`.

The isolated runner used OTP 29.0.3 while the project pins OTP 29.1.1. Direct Mix and formatter exits were 0. The outer wrapper returned 2 because its final comment was attached to the shell exit command. This is scoped current-source qualification only; consolidated release qualification, full FE gates, and HA deployment remain pending.

## Disposition

This exact candidate is current-source scoped-qualified with release qualification pending. No additional product-source patch was required in this revalidation.