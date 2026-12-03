# Matrix signal review: NodeBB and Wanderer

Date: 2026-10-20

## Progress boundary

The canonical lane reconciliation defines 52 behavior lanes and 52 mapped
source repositories. Its raw source census has 53 rows because it also records
one rejected FediGroups attribution candidate. Earlier `51`-repository
progress figures do not account for this denominator and are withdrawn. The
aggregate patch-reviewed and remaining counts must be rebuilt from
per-repository receipts; do not infer a total from this lane note.

The 1,412 historical commit rows across 33 repositories are a separate
October 1 audit corpus. Its exact per-SHA disposition count remains
unreconciled. The numbered review documents and separate API/UI backlog are
not commit counts.

## NodeBB current-head review

The GitHub default-branch API returned `73334d7bbee9e262e6eb030b8c8397023589e3e8`
as the latest head on 2026-10-20. The eight-entry head window was screened,
and the federation, URL, and cache changes were compared against local paths.

- `740511cf0d30547e8aa4969721442e127ff91ab7` retains custom emoji metadata
  when ActivityPub `tag` is a single object. Local Article/Note/Page
  normalization already converts singleton `tag` objects to a list before
  embedded validation; no duplicate normalizer was added.
- `b609bd3f8865ef7340b8c8be855d2e9090228b9d` was the intermediate array-only
  guard for that same issue. The follow-up above handles both arrays and a
  single object.
- `387099ddb7ddc55b27e7568395223f634279ab08` URL-encodes a target ID in
  NodeBB's administrative flag-detail link. That template route is not an
  ActivityPub wire contract, and no equivalent local broken path was
  established.
- `3b778b9b8f39947a60aaa3752c57e53e9206923e` coalesces concurrent LRU/TTL
  cache loader calls. Local remote-object reads already use `Cachex.fetch`,
  while background object fetches have Oban uniqueness and duplicate-job
  cleanup. No second single-flight layer was added.
- `73334d7bbee9e262e6eb030b8c8397023589e3e8` applies configured user settings
  to guests; `31f883f948d152de80d6964b68c6452a043b191d` improves the pending
  registration login message. These are general NodeBB settings/authentication
  behaviors, not federation changes. The remaining entries in the eight-commit
  window are dependency maintenance.

- NodeBB issue [#14601](https://github.com/NodeBB/NodeBB/issues/14601)
  describes a stored-XSS path where remote `Emoji` tag fields were interpolated
  into HTML after the post body had been sanitized. NodeBB's v4.15.0 release
  notes record emoji icon URL validation before rendering:
  [NodeBB v4.15.0](https://newreleases.io/project/github/NodeBB/NodeBB/release/v4.15.0).
- This is not the same raw-string sink in Unfathomably. The BE emoji formatter
  escapes generated attributes and applies the HTML scrubber; the FE renders
  custom emoji as JSX image elements. The FE now additionally accepts only
  HTTP(S) or relative web URLs without embedded credentials. Rejected values
  remain visible as their text shortcode.
- The BE's Article/Note/Page normalizer already converts a singleton `tag`
  object to a list before embedded validation. No duplicate BE normalizer was
  added.

## NodeBB head refresh: 2026-10-20

The official NodeBB commits API returned
`900d99ea5ff9010d3cc9ab8d5bb9282760408080` as the latest default-branch
commit, after the previously recorded `73334d7bbee9e262e6eb030b8c8397023589e3e8`.
The latest three commits were reviewed from their exact patches:

- `900d99ea5ff9010d3cc9ab8d5bb9282760408080` changes chat, post, and topic
  position redirects from permanent to temporary. Those URLs encode mutable
  ordering positions. The BE has no equivalent permanent redirect for a
  timeline post/topic position; its 301/308 handling is only for outbound
  publisher response classification. No corresponding cache bug was found.
- `73334d7bbee9e262e6eb030b8c8397023589e3e8` applies NodeBB's ACP-configured
  user settings to guests. This is a NodeBB client-configuration behavior,
  not ActivityPub federation behavior, and has no direct port in our API.
- `740511cf0d30547e8aa4969721442e127ff91ab7` handles singleton ActivityPub
  `tag` objects; the existing BE normalization already covers that shape.

Disposition: the latest three NodeBB commits have exact patch dispositions;
no product-source change is justified by this window. This supersedes the
older NodeBB head value above without changing the separate 1,412-row
historical corpus count.

## Wanderer current-head review

The GitHub default-branch API returned
`298d3369354862d96bd1f769880a047ca90e2b2e` as the latest head on 2026-10-20.
The eight-entry head window was screened, including its federation and route
workflow changes.

- `0f29311ce049079284965f72432aaf3b25ff08b7` keeps outgoing GPX/photo/avatar
  attachments as arrays and accepts a bare attachment object on input. The
  backend already normalizes singleton attachment objects and arrays, with
  regression coverage for singleton inputs; no parallel compatibility path
  was introduced.
- `298d3369354862d96bd1f769880a047ca90e2b2e` removes a PocketBase month filter
  that hid notifications for most of the year. Neither the BE nor FE contains
  that `created<=@month` filter, so the defect does not reproduce locally.
- `4414f7948c67690b5a60fef7cc71e56c2f3f530d` adds GPX serialization that
  joins contiguous route legs while recording segment anchors, so the Wanderer
  editor can restore the user's legs without mutating the in-memory route.
  This is a useful constraint for a future native route editor, but there is
  no matching GPX route-authoring component in the current FE to patch.
- The other entries in the head window are dependency updates; no direct
  federation behavior change was identified.

- Wanderer issue [#1361](https://github.com/open-wanderer/wanderer/issues/1361)
  identifies a PocketBase/SQLite comparison between a text timestamp and a
  numeric month value. That storage/query type mismatch does not transfer to
  Unfathomably's Ecto/PostgreSQL path.
- Singleton ActivityPub attachments are already normalized by the BE and have
  regression coverage. No duplicate BE implementation was added.

## Remaining work

- Reconcile latest-head and patch-review receipts across the 52 mapped source
  repositories. This batch rechecked and reviewed NodeBB and Wanderer; the
  other 50 repository lanes still need comparison with existing receipts, but
  must not all be labelled unreviewed until that deduplication is complete.
- Obtain NeoDB's head from a non-rate-limited authoritative source rather than
  retrying the failed API route.
- Reconcile every stable commit SHA in the 1,412-row historical corpus against
  the existing review receipts before reporting a completed/remaining total.
- Continue the Mastodon Oct 12-20 patch pass: 119 commit subjects were
  screened, 6 patches received full review, and 113 still need patch-level
  disposition.
- Qualify the existing source changes for the Bonfire group capability,
  NodeBB group moderation boundary, Manyfold OAuth-app ownership guard, and
  NIP-01 empty-selector rejection. These are unqualified; no deployment is
  claimed here.

No backend runtime code, BE changelog, deployment, or live service was changed
in this batch. The FE URL guard and its focused regression cases are authored
but not executed in this environment.

## NodeBB current-head refresh: 2026-10-21

The official NodeBB commits API returned
`acca7f3471abd1c9ad1748a982b2408afa9dda73` as the newest default-branch head.
Its exact diff reads topic tags from the existing topic hash while removing a
crosspost. This is an internal storage/query refactor, not an ActivityPub wire
change.

Commit `1a90f8a4b530fae7d820aa5a66c9d41c9c4fabe7` was also patch-reviewed. It
normalizes NodeBB category IDs to strings before privilege and crosspost checks,
preventing a JavaScript type-coercion mismatch in NodeBB's own category
authorization paths. The patch does not change the federated payload contract,
and no equivalent category-ID path or coercion defect was identified in
Unfathomably. No product-source change is selected.

This refresh updates one repository's head evidence only. It does not change
the whole-matrix numerator, which remains unreconciled by canonical repository
and full commit SHA.
