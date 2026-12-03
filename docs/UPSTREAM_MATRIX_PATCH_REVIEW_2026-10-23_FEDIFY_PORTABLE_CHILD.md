# Fedify portable signed-child review

Date: 2026-10-23

Candidate: `fedify-dev/fedify@775bbc35035722d1233552f716584087901641fc` (`Refuse rebuilt signed children in portable sends`).

## Patch and local owner

The recorded patch review says portable sends must retain a signed child's own context instead of rebuilding it. The existing comparison is in `docs/UPSTREAM_MATRIX_PROOFS_2026-10-01.md`. That proof separates this transport behavior from the FEP-ef61 portable ID, gateway-controller, and routing feature.

Current canonical BE `lib` and FE `src` have no portable gateway send owner. A bounded source search for FEP-ef61, `apgateway`, `Recipient.gateways`, and portable gateway routing found only two comments stating that those capabilities are outside the local object-ID and shared-key owners. Current `router.ex` SHA256 is `9BB9F4E13F40CEBACBD4AE22726EA898AD794AC2AC270DD39E1850427E0ACA97`, matching the recorded route-owner check.

## Disposition

Close this commit as no-port for the current application. It concerns a portable-gateway send path that the product does not implement. This does not add portable object support, and it does not change the existing verification or signed-child behavior for supported native flows.

No source change or test was needed. No artifact, changelog, or live node changed.
