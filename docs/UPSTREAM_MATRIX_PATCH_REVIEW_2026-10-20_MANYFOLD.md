# Manyfold current-head review

Reviewed: 2026-10-20

Repository: `https://github.com/manyfold3d/manyfold`

Current head: `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c`

## Disposition

The current-head window was screened as one project lane. The product change
in the window adds a validated administrator setting for generated 3D model
preview resolution (`128x128` through `2048x2048`, default `512x512`) and uses
that value when invoking the F3D thumbnailer. Its associated test fix supplies
the new setting in the request fixture. The remaining window changes concern
CI, migration naming, coverage upload, or dependencies; no direct BE/FE
behavioral port was identified.

The resolution setting is not a direct fit for Unfathomably. Its FE already
offers an explicit, browser-local STL/OBJ preview and a guarded Manyfold model
manifest resolver. It does not generate or persist server-side model-image
derivatives, so there is no derivative resolution to configure. Copying the
setting would add UI/configuration without controlling any real work. Keep
model preview resource limits and consent behavior in the existing client
viewer; reconsider only if Unfathomably adds server-side rendering.

No product source, changelog, or live service was changed in this review.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MANYFOLD.md -->
