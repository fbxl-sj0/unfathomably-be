# Sharkey input and select current-source review

Date: 2026-10-23

Candidate: `TransFem-org/Sharkey@2f1b726a80e0db8b5aa6273afb69c578882c1481`

Upstream diff SHA256: `E4ADA910D8CB48BF777EEBBFA6998D92AF42FC32AC0D9D73D569FBE75A9EAB6C`.

## Native scope

The native input owner places adornments from the active text direction and reserves their measured width. The select owner keeps its arrow and compound-field spacing correct in right-to-left and nested-direction layouts. The input/select entries are already recorded in the FE `CHANGELOG.md`. The FE has no matching analog, digital, or Unix clock widget; relative-timestamp tab lifecycle is a separate owner.

## Current-source evidence

The existing focused receipt reran `src/components/ui/input.test.tsx` and `src/components/ui/select.direction.test.tsx` on Node 26.12.1 and Vitest 5.0.3: 24 tests passed in 65.26 seconds. Receipt: `E:\codex-state\native-api-ui-sharkey-input-select-focused-20261023T024556Z\qualification.json`, SHA256 `6F6C7AC07CA95DB618A204D03E2EDC4CE1D6B4A7E96CB21021BE666732E432E8`.

The current source hashes still match that receipt:

- `input.tsx`: `96E269473078A543FB86E84698AB8E3F4B48BD30D8B7C01C7B7B6F2CE0E25B5B`
- `select.tsx`: `BAE952BB72D3F9F64C819B3E230955BB666F12A061D9645A4B56B3189CFC1DF3`
- `input.test.tsx`: `40A6D3E607EEF5D469F940716BF4579B81615915E13254D5787FE5140C0DD4B4`
- `select.direction.test.tsx`: `C0B475662D8291C0C0D20104F3E11833D099890C37A14E3C4171A91B90582D0B`
- `useInputAdornmentPadding.ts`: `D8A624EBD75D92665E93146EA46DD457BD3CF06D75A911E074774CDA9FE55930`

## Remaining qualification

This is scoped current-source evidence. The broader saved FE receipt still has six original-contract failures, the full FE release gate remains open, and the 2026-10-21 live probe found the input bundle and source map returning 404 while the live root selected an older bundle. Build and deploy one immutable FE artifact to social-b then social-a, and verify the served input bundle and browser geometry before calling this owner complete. No production source, build artifact, changelog, or live node changed in this revalidation.

