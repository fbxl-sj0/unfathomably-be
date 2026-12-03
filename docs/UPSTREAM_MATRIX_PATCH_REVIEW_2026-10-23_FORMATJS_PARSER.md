# Mastodon FormatJS ICU parser dependency review

## Candidate

- Upstream: `mastodon/mastodon@8cf326a4233a819fb48949e899bd210acfc3ef92`
- Primary diff SHA256: `0f4fa536caff9e8c41c1f34699d0801752485783abe98fa19b3ffba33f499bdd`
- Original disposition: `formatjs_transitive_owner_contract_stage3_open`

The upstream patch changes dependency manifests and lockfiles. Mastodon's
`@formatjs/unplugin` is not used here, but the patch also advances shared ICU
parser and TypeScript transformer dependencies. That transitive behavior
required a local owner and compatibility check.

## Local result

- Added the root Yarn resolution
  `@formatjs/icu-messageformat-parser: 3.5.21` in `package.json`.
- `yarn.lock` resolves the parser to 3.5.21 for `@formatjs/intl`,
  `intl-messageformat`, `react-intl`, `@formatjs/ts-transformer`, and
  `eslint-plugin-formatjs`. `yarn why @formatjs/icu-messageformat-parser`
  confirmed those parents use 3.5.21.
- The selected runtime parent versions are `@formatjs/intl@4.2.1`,
  `intl-messageformat@11.2.15`, and `react-intl@10.2.2`. Their ranges accept
  the parser minor release. No direct `@formatjs/unplugin` dependency was added.
- `yarn install --immutable --mode=skip-build` passed with Node 26.12.1 and
  Yarn 4.18.1. The resulting `package.json` SHA256 is
  `BFEC29459624A947F3835D99D1FDCB5B8FD4757AB9384153B37DEA3409A7C4A6`; the
  `yarn.lock` SHA256 is
  `AA13143E3774CE4A19EBFBC44E4DFF33030B39CDE6C53546662898E563F83787`.
- The FE `CHANGELOG.md` and `public/changelog.txt` record the parser update.

The upstream parser changelog documents the Unicode regular-expression
fallback in 3.5.20 and compatibility with a patched `String.startsWith` in
3.5.21. The local FE test suite, production build, browser checks, and complete
release qualification have not yet run against this dependency update.

## Disposition

`native_formatjs_icu_parser_resolution_3_5_21_implemented_release_pending`

The dependency owner review and locked install are complete. Global FE release
qualification and live deployment remain pending; this disposition does not
claim those gates passed.
