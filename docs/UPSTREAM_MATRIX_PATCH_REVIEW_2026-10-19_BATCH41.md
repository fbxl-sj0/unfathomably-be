# Upstream matrix patch review, Batch 41

## Source reviewed

- Manyfold PR #6325, “New interactive renderer using F3D; displays STEP and a whole load more,” merged October 6, 2026. The final listed source commit is 3caffcbafaf822e6f5a23754a71cd81c2151ce3f.
- The merge adds an F3D WebAssembly renderer, broadens supported CAD/model formats, reports loading progress, handles multiple canvases, and keeps Three.js preferred when it already supports a file.

## Local comparison and disposition

- The canonical FE already has a user-initiated 3D preview component with a 32 MiB response limit, credential-free requests, manual redirect rejection, no referrer, local/private-address rejection, cancellation, WebGL resource cleanup, and visible errors/retry.
- Its supported geometry is intentionally narrower: direct STL/OBJ files and public Manyfold model pages that resolve to an STL/OBJ file. The Worlds composer accepts additional formats such as 3MF, but those remain downloadable rather than locally previewable.
- Do not port the F3D WASM/CSP change as-is. The reviewed patch adds unsafe-eval to script-src, which conflicts with Unfathomably's opt-in-only unsafe-eval policy.
- Do not add Three.js ThreeMFLoader without resolving its ZIP parser dependency. The Three.js project has a public report for CVE-2026-45820: its vendored fflate 0.8.2 ZIP64 extra-field scan can hang indefinitely on a crafted archive; the report identifies fflate 0.8.3 as fixed. Unfathomably does not currently import ThreeMFLoader, so this audit does not establish an existing exposure.
- A safe 3MF preview remains a real product gap, but it needs a bounded parser/decompression design and hostile archive regression cases before implementation. No runtime source, dependency, or changelog change is justified by this review alone.

## Qualification

- This was a source and security review only; no code changed, so no test or build was run.
- No production deployment was performed.

## Sources

- https://github.com/manyfold3d/manyfold/pull/6325
- https://threejs.org/docs/pages/ThreeMFLoader.html
- https://github.com/mrdoob/three.js/issues/34736
