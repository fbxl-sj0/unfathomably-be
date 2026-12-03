# Upstream matrix patch review: Iceshrimp JS

## Scope

- Repository: `iceshrimp/iceshrimp`, current `dev` head `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`.
- Compared the recent security and compatibility changes available from the official Forgejo source with the corresponding Unfathomably boundaries.

## Disposition

- Admin endpoint authorization is already enforced through Unfathomably's admin pipeline and scoped OAuth permissions. No parallel, weaker route-level check is needed.
- Credential failures use a generic local response, avoiding account-enumeration detail. The upstream response distinction is not adopted.
- Password-reset and confirmation-resend paths already have explicit rate limits.
- Notification delivery and reads already exclude relationships blocked in either direction.
- Local image processing uses a stricter megapixel and dimension ceiling than the reviewed upstream limit.
- XML parsing disables entity expansion. Local XML string replacement is global, so the JavaScript single-replacement-to-`replaceAll` fix has no direct analogue to port.
- Production CSP is centralized and does not enable unsafe script evaluation by default. The separate mailbox-preview pipeline is development-only and does not weaken production responses.
- WebAuthn authenticator-data validation and authenticator-key removal do not map to a local WebAuthn feature; Unfathomably's current two-factor implementation is TOTP-based.
- The local TLS key blocklist remains present for the compromised eMudhra public keys; this review does not remove or weaken that independent protection.

## Result

The reviewed Iceshrimp JS changes are already covered by stronger or architecture-appropriate local controls, or depend on a feature Unfathomably does not implement. No new source change is justified by this slice.

Current matrix patch-review coverage after this batch: not a valid completion ratio; global numerator unreconciled to 52 lanes lanes dispositioned. This is patch-review status, not a claim that every matrix test or live peer qualification has passed. The separate WAFRN regression-test qualification gap remains open.

<!-- end of BATCH_BU.md -->
