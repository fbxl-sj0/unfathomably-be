# Mastodon rolling-week commit review batch - 2026-10-20

## Window

The GitHub commits API was queried for the rolling seven-day interval
2026-10-13 23:40:39 UTC through 2026-10-20 23:40:39 UTC. It returned 110
commits. Before this batch, 17 distinct full SHAs in that interval matched
dedicated UPSTREAM_MATRIX_PATCH_REVIEW files. This batch adds dispositions for
five previously unmatched commits. These receipt counts do not establish that
every other unmatched commit is unreviewed or actionable.

## Dispositions

### Search results visibility

Mastodon commit
[ee95264639c27a2476edbcb05ee3acee3ffab26f](https://github.com/mastodon/mastodon/commit/ee95264639c27a2476edbcb05ee3acee3ffab26f)
changes the status-section condition from an empty-results check to a
non-empty-results check.

Unfathomably FE already renders the statuses branch when
results.statuses.size > 0. Its focused regression asserts that a non-empty
status result appears in the list. The test passed: 1 file, 1 test. No source
change was needed.

### Pending follow versus chat eligibility

Mastodon commit
[4fc2088330c23684d19e6e7be5aebea08a8c68f8](https://github.com/mastodon/mastodon/commit/4fc2088330c23684d19e6e7be5aebea08a8c68f8)
prevents its direct-message action from being offered while a follow request
is pending.

Unfathomably's profile action is a separate chat capability: it is shown when
the target explicitly accepts chat messages, or under the configured
followers-only chat policy when the target follows the viewer. It does not
infer chat permission from a pending follow request. The Mastodon relationship
state is not a missing guard in this FE path; no change was selected.

### Menu shift-click handling

Mastodon commit
[043b0cca5689467626c07d3da2b2a5866d862f21](https://github.com/mastodon/mastodon/commit/043b0cca5689467626c07d3da2b2a5866d862f21)
passes the click event to menu lifecycle callbacks so Shift-click can trigger
quick boost without opening the menu.

Unfathomably's dropdown menu already has a dedicated onShiftClick path, and
the status action bar handles Shift-click as the quick interaction path.
Mastodon's callback plumbing is not needed here; no change was selected.

### Quoted-status display variant

Mastodon commit
[4b4594923341d3f0209ecf21fbb198513ec5c008](https://github.com/mastodon/mastodon/commit/4b4594923341d3f0209ecf21fbb198513ec5c008)
changes Mastodon's status-context default and marks an unavailable quote card
unclickable.

Unfathomably renders quotes with a separate nested-status component rather
than Mastodon's context-variant status card. Missing quoted statuses are not
rendered as clickable error cards; blocked and filtered quote placeholders are
non-interactive until explicitly revealed. The specific failure mode does not
map to this implementation; no change was selected.

### Pending-account email interpolation

Mastodon commit
[e955e18e7e33c1978699945f92a177b9af94d269](https://github.com/mastodon/mastodon/commit/e955e18e7e33c1978699945f92a177b9af94d269)
supplies an instance interpolation value to its pending-account email
template.

Unfathomably's account-approval mailer and email templates use a different
flow; there is no matching new_pending_accounts template or interpolation call
to repair. No direct port was selected.

## Qualification boundary

The focused FE test command was
corepack yarn vitest run src/features/compose/components/search-results.test.tsx
with Corepack network access disabled. It passed 1/1. No product source,
changelog, build artifact, or live service changed in this batch.

<!-- end of review -->
+
## Rolling-window addendum, 2026-10-20

At 2026-10-20 23:43:58 UTC the exact rolling interval still contained 110
commits. The following two reviewed SHAs are in that interval.

### Post-card click boundaries

Mastodon commit
[2517dd0f6a17e7af2e4877003c9c75844f23201a](https://github.com/mastodon/mastodon/commit/2517dd0f6a17e7af2e4877003c9c75844f23201a)
adds primary-card links and event boundaries so nested quotes and other
interactive post content do not activate the parent card.

Unfathomably opens statuses from its card-level handler and gives a nested
quote its own click and middle-click route. The quote handler stops
propagation. Its focused regression suite passed 6/6, including parent-card
isolation. The Mastodon link-overlay implementation is not needed for this FE
structure; no source change was selected.

### Confirmation action in account email

Mastodon commit
[2edbd803e2fd5903cc68fb7874e9b40d6c9b817a](https://github.com/mastodon/mastodon/commit/2edbd803e2fd5903cc68fb7874e9b40d6c9b817a)
removes a conditional around its account-confirmation action.

Unfathomably's account-confirmation email builds the confirmation URL and
includes the activation link without the Mastodon created-by-application
condition. The desired action is already present; no source change was
selected.

These two distinct in-window SHAs raise the dedicated patch-review receipt join
from 22 to 24. At this snapshot, 86 commits lack a dedicated-file match. No
product source, changelog, build artifact, or live service changed.

<!-- end rolling-window addendum -->

## Addendum: rolling Mastodon week, six further SHA dispositions (2026-10-20)

- `21c51cfa220a5777177d4987c9450ef03a21342d`: no direct port; the local `PreviewCard` does not render a card-author field.
- `78b37bfb9eebfd3784d04dbadaa61100ec4b5f7c`: no direct port; local account names are plain React text with explicit semibold styling, not the rich-name HTML affected upstream.
- `57b000c5e80c46de6106ed6dd1a6717c3828f6bb`: no matching paste-to-quote workflow; quote composition is initiated from explicit status actions.
- `9b70bb49d614a6fbe90884458875c70292bf213f`: Rails/Doorkeeper registration cancel handling has no direct implementation target in the Pleroma-based backend.
- `3c3a10047c24ca733409a5dc18dd1d998c574fdd8`: no pending-account notification cursor exists locally; approval-pending emails are user-specific.
- `b1c33364f838c34b685671494f53826ae821e8fb`: actionable. The saved `systemFont` preference had no consumer. Wired it into `SoapboxHead` and the global sans stack, preserving locale-specific important font utilities. Focused regression: `corepack yarn vitest run src/init/soapbox-head.system-font.test.tsx`, 2/2 passed. The test verifies preference-to-class wiring; it does not claim browser rasterization qualification.

Rolling-week receipt count is now 30/110, leaving 80 SHAs unmatched in the dedicated review receipt. Unmatched means receipt coverage is absent, not that each SHA is an actionable defect.
## Follow-on review dispositions (2026-10-20)

Rolling Mastodon window: 34 of 110 commits have exact-SHA dispositions; 76 remain unmatched. This batch closes four commits:

- `cd72a2faf88675483f306c6445a13b4a5068f196`: tag-feed cursor filtering is not a safe direct port because the local feed keyset is Activity-based while hashtag membership is Object-based; a query optimization needs an activity-aware cursor and query-plan evidence.
- `ed6f3be007001e3e9b96e63cd0e8c4cef23752cd`: no additional ML-DSA-44 port selected; local BE already has bounded key parsing, algorithm binding, verification-method delegation, and focused coverage. Runtime qualification remains separate.
- `f65db5bf245d7914f489f9af4336ef01d009f6f6`: the Home timeline `since_id`/`min_id` pagination behavior is already covered locally by adjacent-page and bounded-cursor controller tests; no duplicate port selected.
- `17a3b279e49b1adc85c7fdce5855037943959069`: Mastodon's combined per-status existence query is not copied directly. Local status rendering preloads bookmark/thread-mute state and derives other flags from hydrated activity/object data; further optimization requires query-count/plan evidence.

`4fc2088330c23684d19e6e7be5aebea08a8c68f8` (pending-follow profile button) is not counted: the upstream diff was screened, but the local header condition was not fully compared. The Akkoma short SHA `a69f0b9e328d` could not be resolved through the upstream patch/API or exact-SHA search, so it remains a source-crosswalk mismatch rather than a reviewed code change. SourceHut microblog.pub commit `9c8693ea555d6363c8e56798df640489fa6b4f44` already has a patch-level receipt; the stale unresolved label should not be counted as open work.
