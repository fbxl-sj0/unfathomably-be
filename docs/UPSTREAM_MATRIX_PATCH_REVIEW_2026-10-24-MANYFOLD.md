# Manyfold matrix review: 2026-10-24

This note records the current Manyfold changes inspected for applicability to
Unfathomably's federated model presentations. It does not close the broader
matrix lane.

## Findings

- `fa2440d33aad` registers VTKHDF, including the `.hdf` extension.
- `88f8bcda998b` recognizes additional media types and extensions for Draco,
  BREP, FreeCAD, and VTK multiblock files.
- `818192c9f3bc`, `66357a850997`, and `add7f722be4b` concern Manyfold's F3D
  renderer, background blending, and FreeCAD thumbnail selection.
- These are primarily Manyfold's model-file catalog and renderer pipeline,
  rather than changes to ActivityPub delivery or object ownership. Adding an
  F3D renderer is not a safe direct port: it introduces a separate browser
  parser/rendering surface and resource limits.
- The frontend already labels model-family source cards as 3D models, shows a
  supplied thumbnail, and uses validated HTTP(S) links for opening the source
  item or media. Inline media detection intentionally handles only image,
  audio, and video MIME types, so a 3D file is not mistakenly played as audio
  or video. See
  `../unfathomably-fe/src/features/federation/source-item-media.ts` and
  `../unfathomably-fe/src/features/federation/native-source-item-card.tsx`.

No direct federation fix was justified by these commits. A native in-page model
viewer remains a distinct product feature; it should be designed around a
strict format allowlist, bounded downloads, and isolated parsing rather than
added as a MIME alias alone.

No production code, tests, release changelog, or deployment was changed during
this review.

# end of review
