# Mastodon October 1 matrix closeout

Project: Unfathomably social stack

Purpose: Record final review decisions and deployment evidence for the remaining Mastodon commits in the October 1 matrix.

Responsibilities: Tie each SHA to its local adaptation or no-port decision and record the FE/BE release evidence.

This document does not close other platform rows or the separate historical commit-count cohort.

## Scope and result

The source artifact is docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv. It contains
1,412 unique project/SHA rows, including 101 Mastodon rows and 10 Pleroma rows.
This closeout reconciles a designated 20-commit Mastodon cohort and four earlier
Mastodon UI rows that were awaiting FE release qualification. One cohort row,
the ESLint update `cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d`, was already closed
in the CSV as a no-port decision and was not reviewed again here. The other 19
cohort rows and the four FE release-qualification rows were pending. Non-
ActivityPub Discourse rows are outside this scope.

Across the 20-commit cohort there are 14 local adaptations and six no-port
decisions. Of the 19 rows newly dispositioned in this closeout, 14 received
local adaptations and five received no-port decisions; the remaining no-port
decision was already closed on the ESLint row noted above. The four earlier UI
rows were already implemented and are now release-qualified. All 101 Mastodon
rows in this matrix now have a disposition, with no pending review rows. The
iOS/WebKit scroll interaction remains explicitly deferred because no physical
device qualification was available. The 10 Pleroma rows were already
dispositioned and are unchanged here.

Final matrix SHA-256: `6d2d976dd8ba4fce3e35d9fc3aff43d31e2d8a78fceb7adcf3e73e90d87fdd4f`.
The byte-identical pre-closeout copy is retained at
`.codex-deploy/uf-mastodon-fasp-20261202T2045Z-r1/UPSTREAM_MATRIX_WINDOW_2026-10-01.pre-closeout.csv`
with SHA-256 `dea759d0dd3280f5b6a2681aa21381caf8e57eaa248e63db5284bd60aa23ab74`.

## Detailed review decisions

| Commit SHA | Upstream change | Local decision |
| --- | --- | --- |
| 7ad82554f85618959918293b66935a36ac714eb3 | FASP capability database model | Added a fail-closed check requiring both operator activation and the provider's current advertisement of the exact capability ID and version. Kept version-specific local activation state; did not copy the upstream database refactor or callback placement. Deployed on both BE nodes. |
| 0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a | Lockfile maintenance | No dependency port. Local versions are current or newer, including @exodus/bytes 1.16, ansi-regex 6.6, bundle-name 4.1.1, regenerate 10.3, and tldts 7.4.19. The local FE lockfile remains the dependency source of truth. |
| cc10de7b97ba491f5633307d3dc417c786877a07 | Self-delete confirmation | Kept the local password challenge and owner-bound confirmation. The account-switch-safe flow is included in the canonical FE release and verified on both nodes. |
| 083ac4bef6e6163b64355d40ced04ab390f72344 | Crowdin translations #40756 | Applied the Italian exclusive-list hint where it matches local wording; existing German wording is equivalent. Ignored the unsupported nan-TW catalogue. |
| 0a8f15aa141b15bc4bc129785b4ee7d480515c13 | Icon-button tooltips | Kept the native Floating UI implementation and repaired keyboard focus, ARIA, refs, event preservation, and dismissal without adding React Aria or native popover dependencies. |
| 07e58b141049f5d5e58de1f16e1ab3419c21311a | Scroll from a column heading | Added a semantic, focusable heading control that scrolls the correct container while preserving horizontal scroll behavior. |
| 3640cbe10c3de6f0e8313280bfc62b50f6b3cdba | iOS modal overflow | Adapted wrapper hit-testing while preserving draft and captcha guards. Physical WebKit device qualification was not performed. |
| 2d25dda4322c4139b9c779ee1846f9205f98a57f | dotenv 18 update | No port. The local Vite HTML plugin requires dotenv 16; the upstream update belongs to a separate Node streaming service. |
| 35c345010f65b74062bae1d16dcf16924ac6058d | Doorkeeper update | No dependency port. Local OAuth already uses single-use compare-and-swap, identity and redirect checks, PKCE validation, and rollback behavior owned by a different implementation. |
| cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d | ESLint update | Already closed before this closeout; not re-reviewed. No port because the canonical FE already uses ESLint 10.14 with current related packages. |
| fe2ea1342c0cfa6542985944fa868da506aa48dc | Profile subpage headers | Kept owner-specific follower/following headings and semantics in the native profile views. |
| 0f5aa7194f2d533e64c025ee95c7d9860e524eb4 | Mark all notifications read | Kept native notification controls and account/revision-scoped announcement acknowledgements. |
| 87de690f9b250a40f66930cbe4e295b02b530a01 | Mobile compose placement | Kept a contextual route allowlist that preserves Worlds, group workflows, and drafts. |
| 6511e595ecf36205a1745965de4563aaea67f9b6 | Follow-request indicator | Kept shared desktop/mobile and title attention with navigation and no double-counting. |
| 57d8980d716f17369c5215eee272ac0418f8dc6a | About-page footer links | Kept existing visible links and repaired stale locale responses and array dependencies during locale switching. |
| 07144eda6524341446784b1727ca64af3d23ec05 | React exhaustive-deps warnings | Fixed the native Lexical lifecycle for listeners and callbacks, false range positions, and hidden menus. |
| d7bfa8613bb8ab846291a8f2576dc836e50d1bb7 | FormatJS ESLint plugin 8.0.5 | No version port. Local plugin 8.1.4 is newer; the separate local rule adaptation remains in the canonical FE release. |
| 2b0e8b47fa7909637c822e90ce386491a711ee89 | Media attachment lifecycle | No new port. The local FE already pauses hidden audio/video, clears AudioContext refs and closes contexts, and passes the exact attachment list and index to the lightbox. |
| a93d4c87c3750d72346ab861b0f732965d2035e1 | Crowdin translations #40661 | Applied the Finnish follow-request wording; retained other local wording where Mastodon terminology differs. |
| a32a3973dbb5bc243aadd7f04522e3b8a48edeed | Copy profile link | Kept the native clipboard helper fallback and accurate success/failure feedback. |

## Previously implemented FE rows qualified here

| Commit SHA | Upstream change | Qualification |
| --- | --- | --- |
| fcddb6b9a22115582239bdd3a56cbcbfb2cb019d | View-more thread state | Canonical FE 3.9.0 artifact installed and its full manifest verified on both nodes. |
| 63574bd275edfb7b6e277abef2df8223550f271d | Content-warning keyboard submission guard | Canonical FE 3.9.0 artifact installed and its full manifest verified on both nodes. |
| 8cf326a4233a819fb48949e899bd210acfc3ef92 | FormatJS ICU parser resolution | Canonical FE 3.9.0 artifact installed and its full manifest verified on both nodes. |
| 930b664da58bdf3acb76c88d13462056b04815ed | Announcement dismissal | Canonical FE 3.9.0 artifact installed and its full manifest verified on both nodes. |

## Release and live verification

The BE FASP adaptation used release
uf-mastodon-fasp-20261202T2045Z-r1; its scoped overlay contained only
CHANGELOG.md and lib/pleroma/fasp/registration.ex. The follow-up FE version
metadata sync used release uf-fe-version-sync-20261202T2122Z-r1; its scoped
overlay contained only CHANGELOG.md and lib/soapbox.ex. Each node has retained
per-release, two-file rollback copies under
/var/backups/unfathomably/<release-id>/.

Both BE releases passed mix compile --warnings-as-errors and
build_scripts/unfathomably-runtime-check.exs on social-b and social-a while the
target node was stopped and drained. No database migration was run. The FASP
test file is in canonical source; the targeted ExUnit command could not reach
assertions on Windows because the vendored gun build invokes uname, which is
unavailable there. No test-suite pass is claimed.

The final BE hashes are identical on both nodes:

| File | SHA-256 |
| --- | --- |
| CHANGELOG.md | 372a4adb9c304788c08e95f56ab15e761d931be478c2fc805669a1872e8024fc |
| lib/pleroma/fasp/registration.ex | 59ff178a5d3389eafdb6e5a56b0ab6764ba7eabedd3fbf074f82ad57a5780426 |
| lib/soapbox.ex | eae8883dcc3f76264853a6c7ba242d77e94decdf9f4443a019fb7a019c822c46 |

Both nodes report /healthz=alive, /readyz=ready, two connected application
nodes, healthy database state, and replicated media. PostgreSQL reports
social-b streaming from the primary with an active social_b slot. The public
instance endpoint reports FE 3.9.0 after the metadata sync.

The canonical FE 3.9.0 artifact is release
uf-fe-upstream-20261202T1242Z-r1, with archive SHA-256
e278cb57e5a4a17412ee9b83068f0e0aaf227f0cc95010a0b09a7314f55389a4 and
manifest SHA-256
062b14e139ec9cde74a7c6de006e705cd366a21cf44469ca5c5cc21c1b829158.
All 1,982 manifest entries match on social-a and social-b. The root page,
entry bundle, service worker, and public SPA paths returned HTTP 200. This is
HTTP and hash qualification; no interactive browser console or physical iOS
WebKit qualification is claimed.

Temporary source staging and upload files for these releases are removed after
this record is written. Rollback archives are retained.

<!-- end of UPSTREAM_MATRIX_MASTODON_OCT1_CLOSEOUT_2026-12-02.md -->
