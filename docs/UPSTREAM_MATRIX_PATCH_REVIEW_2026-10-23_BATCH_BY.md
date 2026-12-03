# Upstream matrix patch review, 2026-10-23, Batch BY

This receipt continues the current-head patch queue, separately from the 1,412-row historical ledger. The block-synchronization migration belongs to this current-patch workstream; no live migration, guardian, supervisor, or production database operation was performed.

## Iceshrimp security series and eMudhra coverage

- Current `dev` head observed: `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`.
- The public forge exposed commit-list metadata, including a 2026-10-18 to 2026-10-20 security series. Requests for the commit bodies and compare patch redirected to the sign-in page. No code was inferred from commit titles; the Iceshrimp current-head row remains unresolved until the patch contents can be reviewed.
- The official eMudhra incident JSON lists eight unique compromised intermediate SPKI hashes. The canonical BE `TLSKeyBlocklist` contains the same eight hashes, and its test asserts each hash is rejected.
- The official roots JSON identifies `86A1ECBA089C4A8D3BBE2734C612BA341D813E043CF9E8A862CD5C57A36BBE6B` as the `emSign ECC Root CA - G3` cross-signed certificate, not as one of the eight compromised intermediate keys. The BE already filters that exact certificate and retains other selected CA certificates. Source and test wording was corrected to distinguish the cross-certificate from the compromised intermediate keys.
- The advisory's optional system trust-store workaround also blocks AAA Certificate Services. This application keeps that broad trust anchor when present: the eight compromised intermediate keys are rejected directly, while globally distrusting AAA could break unrelated TLS chains. This is an explicit compatibility choice, not an assumption that AAA's root key was compromised.

## Other current-head follow-up

- Discourse advanced by two commits after its previously reviewed head. The lazy-video title escaping change addresses trusted HTML generation; the FE's chat path is DOMPurify-sanitized and rich oEmbed is sandboxed. The new Live-room onebox/presence behavior depends on Discourse's plugin-local room directory and message bus. Neither has an equivalent local input or protocol behavior to port.
- WAFRN's full merge patch remains unavailable through the official Codeberg research route in this pass. The already implemented poll-reply normalization remains recorded separately; the remaining merge changes are not counted as reviewed.
- SourceHut's canonical microblog.pub log remains unavailable (HTTP 418 in the prior attempt); its non-authoritative mirror is too stale to certify current HEAD.
- Current patch-level matrix coverage remains 51/54. The unresolved rows are Iceshrimp JS patch contents, WAFRN merge contents, and canonical microblog.pub HEAD.

## Qualification and deployment

- No runtime behavior changed in this batch. Only the eMudhra CA-store comments and corresponding regression-test descriptions were clarified.
- No tests or builds were run in this batch. The prior Windows test attempt could not reach ExUnit because the native `majic` dependency lacked POSIX/Erlang headers on that toolchain.
- No FE source, product changelog, or live service was changed.
- The legacy ledger's next five `_open` rows were assessed in `UPSTREAM_MATRIX_LEGACY_OPEN_SLICE_2026-10-23_NEXT5.md`; none had sufficient evidence to change its disposition, so the CSV remains unchanged.
