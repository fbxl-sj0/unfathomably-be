# Upstream Matrix Patch Review, 2026-10-23, Batch X

## Manyfold rolling window, Oct 16-22

The official GitHub API returned 98 commits after 2026-10-16T00:00:00Z. The visible window is dominated by automated dependencies and translations; this batch reviews only the F3D viewer changes below and does not claim a disposition for all 98 commits.

### Exact patch findings

- `6f272d29fba2807c3371996a4754629178f7fd46` updates the browser `f3d` package from a nightly 3.5 build to 4.0.0.
- `cf1213e8ba24555e9da8853c82dea4145cf0bc42` adds the Draco runtime package to the base image.
- `4374554cbfb7e7b0f14294581cf5961794911cdb` switches the image to the official Alpine F3D package instead of downloading and installing a custom release APK.
- `119053e55f5e435d375061ead81766cfb3f9f013` replaces a manually maintained extension list with MIME types enumerated from the actual F3D WASM readers, retaining only model/slicer categories. This ties accepted uploads to renderer capability and expands supported formats.

### Local workflow comparison

Unfathomably FE's status-media layer recognizes a broad collection of model extensions and MIME types, including GLB/GLTF. The interactive `NativeModelViewer`, however, currently accepts only STL, OBJ, and PLY. This leaves files labeled as models without an equivalent interactive local preview for several common formats.

This is an actionable FE workflow gap, not a direct port of Manyfold's server-side F3D handler. A safe extension should start with self-contained GLB support and must reject external buffer/image URIs rather than silently fetching arbitrary resources; it also needs bounded file size, geometry/resource limits, malformed-file fallback, and explicit browser qualification. No source change was made in this batch because the existing viewer's complete ownership/disposal and validation contract was not reviewed for a safe parser extension here.

Sources:

- <https://github.com/manyfold3d/manyfold/commit/6f272d29fba2807c3371996a4754629178f7fd46>
- <https://github.com/manyfold3d/manyfold/commit/cf1213e8ba24555e9da8853c82dea4145cf0bc42>
- <https://github.com/manyfold3d/manyfold/commit/4374554cbfb7e7b0f14294581cf5961794911cdb>
- <https://github.com/manyfold3d/manyfold/commit/119053e55f5e435d375061ead81766cfb3f9f013>
