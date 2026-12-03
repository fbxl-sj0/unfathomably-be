# Upstream Matrix Patch Review 2026-10-23 Batch AG

## Scope

Revalidated the Native API/UI ledger row for `funkwhale/funkwhale@6a7835ff6b848d99fb69f0cdb7e99d2a89029bff`, subject `fix: fade inline end of inputs, not start`, candidates 083/084.

The local FE has no animated overflow fade to remove. Its native input component reserves editable text space from rendered adornment border-box widths, applies logical start/end padding, retains fallbacks, and disconnects `ResizeObserver` during cleanup.

## Current-source qualification

The canonical files below match the current FE QA capture:
- `src/components/ui/input.tsx`: `96E269473078A543FB86E84698AB8E3F4B48BD30D8B7C01C7B7B6F2CE0E25B5B`
- `src/components/ui/input.test.tsx`: `40A6D3E607EEF5D469F940716BF4579B81615915E13254D5787FE5140C0DD4B4`
- `src/components/ui/useInputAdornmentPadding.ts`: `D8A624EBD75D92665E93146EA46DD457BD3CF06D75A911E074774CDA9FE55930`
- `src/components/copyable-input.tsx`: `3ADE387C0575E6369FFAC20409EA9DBC0EA3E4103CABA2E35900C35DF2DE1D2D`
- `src/components/copyable-input.geometry.test.tsx`: `D7DEF550DA26E5CDAA2E51CAC461F82A8A50009D33AA87470CEFF5EE5F1AAF8C`
- `tailwind.config.ts`: `57B7ED3F00367B0E06040790B6B7355526E5ED923F2A9C2430F7BB99AD35C60D`

The focused current-source input/select run passed 24/24 tests on Node v26.12.1 and Vitest 5.0.3. Receipt: `E:\codex-state\native-api-ui-sharkey-input-select-focused-20261023T024556Z\qualification.json`, SHA256 `6F6C7AC07CA95DB618A204D03E2EDC4CE1D6B4A7E96CB21021BE666732E432E8`.

A Microsoft Edge 155.0.4283.62 headless run loaded the current generated FE CSS, SHA256 `C918722900A4D0162656C9FB289936B36B065F50929BBF579C0DE232493873AD`. The fixture uses the current `Input` utility classes, logical adornment placement, and measured-width-plus-8px rule. It covers icon, wide prepend, wide append, password action, and combined adornments in LTR and RTL. All 9 scenarios and 10 measurements passed. Text clearance was 9px in every case, including the input's 1px border.

Browser receipt: `E:\codex-state\native-api-ui-input-affix-geometry-20261023T064223\browser-qualification.json`, SHA256 `51128CD2FCB0282B5126A2D6EBCD85BE7944C16B68057918820696276421B086`. The retained fixture and raw DOM output are in the same directory. The fixture measures the current CSS/DOM contract and does not mount the React application; the focused unit receipt separately covers the hook behavior.

The full FE QA capture passed 3,942 tests across 485 files and completed the production build. Strict remains pending: `deps:check` ran with host Node 24.16.0 while the FE pins Node 26.12.1. Strict log SHA256: `D28FE4C7A355F553DA2598C7788D294D61F5F5413AE7C4322D7F2D53EACC67C0`.

## Shared changelog state

The canonical FE `CHANGELOG.md` already contains the input-affix behavior entry, so this batch did not add a duplicate. Its current SHA256 is `CA234E695992D76B444493CFBBF25E3D0437C3BE884903732ACBDCA626CC01DF`; the earlier FE QA capture contains SHA256 `FE428C26DDB75BF54384937AAF5F09FE0AA820FC142E1C0B78ECA88AD8BB2978`. The live changelog was updated after that capture and includes additional shared-owner entries. Preserve it and include its current version in the next consolidated source capture. The FE repository has no `changelog.txt`.

## Disposition

The exact ledger row is now `native_input_affix_geometry_focused_qualified_release_pending`. The selected Native API/UI tally advances from 1,372 dispositioned / 40 open-revalidation to 1,373 / 39 / 1,412 total. FE release qualification, immutable artifact creation, and HA rollout remain pending. No product source or live node changed in this batch.
