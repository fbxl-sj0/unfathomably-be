# ActivityPods current-head review: profile image compression

Source: [ActivityPods commit 447325b127c7325b0be1d0a9dbc2783ca0c436e9](https://github.com/assemblee-virtuelle/activitypods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9)

The official repository API reports this as the `master` head, committed
2026-10-19. The change compresses profile photos during public and private
profile edits, targeting 200 KiB and shrinking large images. Its helper
converts supported inputs to JPEG on a white canvas, which can discard
transparency and animation.

The FE already applies a 400x400 pixel and 200 KiB target to supported profile
JPEG/WebP images in profile editing, and applies the JPEG byte target during
onboarding. Other formats are deliberately preserved. The existing behavior
covers the useful transfer without introducing the upstream conversion loss;
no runtime change is selected.
