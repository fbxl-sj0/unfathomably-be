# Mobilizon head review, 2026-10-21

## Reviewed upstream state

- Official repository: `framasoft/mobilizon`, now maintained at `kaihuri/mobilizon`.
- Current `main` head: `f2590486`, release preparation (2026-09-30).
- Relevant recent commits inspected: `b00757c2` adds bounded retry and a longer receive timeout to the remote-media downloader; `ff6cf4a0` reverses removal of the actor `todos_url` field after federation regression; `25a9304d` moves inline theme initialization to an external script for CSP compatibility; `1bf5107a` removes unavailable avatar/header URLs from a test fixture and pins a dependency after a reported regression.

## Unfathomably disposition

No code change selected. Mobilizon's retry is confined to its dedicated remote-media downloader. Unfathomably's user-facing media proxy has bounded origin admission, honors upstream `Retry-After` on 429, and deliberately avoids retry amplification in background warming; applying five delayed retries to interactive proxy requests would add latency and multiply remote traffic. The avatar URL change is test-fixture data, not a production federation repair. Retaining `todos_url` is a useful migration lesson, but this commit only reverses a Mobilizon-specific schema change and does not establish an equivalent field removal in Unfathomably. Moving the theme script out of inline HTML is already consistent with our CSP posture; no corresponding inline initializer was identified in this lane.

This was a source review, not a test run. No FE change, BE behavior change, or deployment was made for this lane.
