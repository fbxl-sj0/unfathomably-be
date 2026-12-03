# Matrix head review: Friendica image decode budget

- Repository: `friendica/friendica`
- Head reviewed: `faf0ce587f0d8a289efd84b6ab997d956ccd0ea9`
- Upstream commit: [Skip GD decoding of images that do not fit into the memory limit](https://github.com/friendica/friendica/commit/faf0ce587f0d8a289efd84b6ab997d956ccd0ea9)
- Patch scope: preflight image dimensions before GD decoding, estimate decode plus a second processing bitmap, and add boundary tests.

## Unfathomably disposition

Already covered through a different runtime design. `priv/media_image.py` checks decoded dimensions before optional blurhash work against its ImageMagick budget, and `priv/media_sandbox.py` applies an address-space limit to the image worker. This protects the image path without importing PHP/GD-specific code.

No source change selected. The existing isolated helper and resource cap are the appropriate local mechanism; a second pixel-budget implementation would duplicate the current guard. No new build, lint, test, or deployment was run for this review.
