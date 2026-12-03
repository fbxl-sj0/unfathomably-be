# Upstream matrix patch review: Mastodon composer and navigation

Reviewed the current Mastodon commit slice returned by the official GitHub
commits API on 2026-10-20. The five latest entries were:

- `2c540e458d6bb99ecb7729aec82078fc3dd2e175`: Renovate schedule adjustment
  for GitHub Actions. CI policy only; no application behavior to port.
- `ff9c250ca6fa7acdf73330f8824c4f9b35d89582`: media-hotkey missing-state
  guard. This was implemented in the preceding FE batch and remains awaiting
  qualification.
- `6fa8cd61e5298c89d973045b19ce46422b23d05a`: composer accessibility fixes.
  Unfathomably already linked the editor to persistent help text and restored
  focus after server publish failure, but it did not expose client validation
  as `aria-invalid`, conditionally declare the editor required, or associate
  the visible validation warning with the editor. The FE now derives those
  attributes from its existing empty/length validation and preserves valid
  media-, poll-, and quote-only submissions. Invalid attempts restore editor
  focus after the warning state renders.
- `1457eb25dec717f1eed68850f20f393266ffa5fb`: aligns a media badge with
  Mastodon's `type-label` design token and flex layout. The token and component
  system are Mastodon-specific; no behavior or equivalent layout defect was
  established for Unfathomably.
- `c9144de3379263340bf667304e0e9552554cb4f0`: adds composer elevation styling
  and contains overscroll in the navigation panel. The elevation styling was
  not copied because Unfathomably follows the configured theme and existing
  surface language. The scroll containment behavior maps to the FE's
  overflow-scrolling mobile sidebar and is implemented with a regression test.

The related Pixelfed `fa72b9b1fa488cec077b5a5d3a3e9968445433b9` home-timeline
repair was also compared. Pixelfed removes invalid IDs from a Redis timeline
list; Unfathomably's home feed reads Activity rows from SQL, so that stale-list
failure mode has no direct equivalent and no janitor change was selected.

This receipt covers these exact commits only. It does not close either
platform's full commit history or the full matrix. Qualification and deployment
are recorded separately from source review.
