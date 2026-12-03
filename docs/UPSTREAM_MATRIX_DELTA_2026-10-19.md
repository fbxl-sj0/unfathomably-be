# Upstream matrix delta - 2026-10-19

## ActivityPods and mutual-aid image uploads

- ActivityPods commit [`447325b127c7`](https://github.com/activitypods/activitypods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9) compresses profile pictures before upload.
- mutual-aid.app commit [`4071d5de07a7`](https://github.com/reconnexion/mutual-aid.app/commit/4071d5de07a7919fe61b39eea823df98f9793ee7) compresses marketplace photos before upload.
- The FE already downsizes profile images by pixel count, but an image below that count can still be very large in bytes. The FE now also targets 200 KiB for avatars and 1 MiB for headers. Only JPEG/WebP use lossy quality retries; PNG transparency, animated GIFs, SVGs, and unsupported canvas encoders retain the original file.
- Added focused tests for the byte target, format preservation, canvas fallback, stale resize completions, and clearing a file while processing. Qualification and deployment remain pending.
- This is a patch-level disposition for those two current heads only. It does not complete the 52-lane current-head audit; some repository APIs were rate-limited and the Gancio patch endpoint was inaccessible, so remaining heads still need authoritative retrieval and review.
