# NeoDB seven-day matrix review

## Scope and disposition

Reviewed all five commits returned for neodb-social/neodb between 2026-10-16 18:36:04 UTC and 2026-10-23 18:36:04 UTC. The matrix CSV was not edited.

The upload fixes for multi-picture JPEG/MPO and EXIF orientation are a meaningful media-path signal. Unfathomably already handles the same invariants in its native image driver: ImageMagick identify supplies display orientation, the driver swaps reported axes for EXIF orientations 5-8, and thumbnail conversion selects frame zero and applies -auto-orient. The original upload is never rewritten, so a failed EXIF metadata rewrite cannot leave stored dimensions inconsistent with the pixels. Existing driver tests cover all eight EXIF orientations, first-frame dimensions, and retaining oriented dimensions when optional thumbnail generation fails. No duplicate upload-pipeline port is justified.
The dismissed-item/source-filter recommendation API is NeoDB-specific discovery behavior. It may inform a future Worlds recommendation workflow, but there is no same-owner API or recommendation ranking contract to extend in this commit-sized pass. Mark-all-conversations-read and button styling are ordinary NeoDB UI changes with no useful protocol-level port. The dependency-only commit was not treated as a dependency audit.

The review found no product-source or changelog change to make. It did expose stale expectations in test/pleroma/helpers/media_image_driver_test.py: the test referenced the removed image-dimension helper name and expected oversized images to bypass the current bounded-raster rejection. Those assertions now match image_dimensions_allowed and ImageDimensionsExceeded.

Focused qualification passed 5/5 for first-frame selection, EXIF axis handling, the dimension limit, rejecting over-limit images before thumbnail conversion, and preserving orientation dimensions after thumbnail failure. The complete driver file ran 12 tests: 10 passed; two could not run on this Windows interpreter because symlink creation lacks the required privilege and the sandbox imports Linux's resource module. These are host-platform limitations, not passing Linux qualification. No deployment was performed.

## Reviewed commits

| Commit | UTC | Subject | Disposition |
| --- | --- | --- | --- |
| 3cee2101a0cbef4c9b66920cf39df91519db3c87 | 2026-10-20T03:35:33Z | Keep upload dimensions consistent when the EXIF rewrite fails With in_place=True, exif_transpose rotates the pixels before it rewrites the EXIF. If that rewrite raised, the width and height swap was skipped and the stored size no longer matched the thumbnail. Take the returned copy instead, so a failure leaves the image unrotated, and swap the stored size only when the image size changed. | Already covered by the native image driver and focused tests. |
| cb877ba099f6f2c8331d6de84e786369e2d70df7 | 2026-10-20T03:07:45Z | Fix image upload thumbnails for iPhone photos and EXIF orientation Takahe.upload_image called thumbnail() on the opened image and then saved it with save_all=True. For a multi-picture JPEG (MPO, the format of iPhone photos) save_all seeks into the extra frame and Pillow raises "image file is truncated", so post images, note attachments and collection covers in that format were dropped. An animated GIF did not fail, but its thumbnail kept every frame at full size. Make the thumbnail from a copy of the first frame, as takahe's own resize_image does, and apply the EXIF orientation to it. Store the oriented width and height, which match how browsers show the original file. | Already covered by the native image driver and focused tests. |
| 367b7aa566feb4c6527b5a7ace0e0b84b67d4e9d | 2026-10-22T02:52:09Z | upgrade deps | Dependency-only; outside this platform behavior review. |
| 7c834971285b2cd243ae68ef6ccda018e267289b | 2026-10-20T02:52:05Z | Add recommendation API for dismissed items and a source filter | NeoDB-specific dismissed-item discovery behavior; no compatible local owner. |
| dc8ea89b88e451737c950d0594ba4289683fd6d6 | 2026-10-20T02:24:53Z | Round message header buttons and mark all messages as read Pico's button[type=submit] { width: 100% } outranked .dc-nav, so a round submit button alone in a <form> shrank to its icon width and showed as an oval. button.dc-nav restores the 2rem circle. The message list gains a "Mark all as read" button, shown while any conversation is unread, like the one on notifications. | NeoDB UI/API behavior; no protocol-level port. |

Evidence: official GitHub commit API for neodb-social/neodb and focused patches for the upload/orientation, recommendation, and conversation commits.
