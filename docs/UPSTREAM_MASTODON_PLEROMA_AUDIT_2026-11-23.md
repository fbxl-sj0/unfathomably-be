<!--
  Project: Unfathomably upstream maintenance
  File: UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md
  Purpose: Record the upstream commit range and local applicability decisions.
  Responsibilities: Preserve review boundaries, adaptation provenance, and validation evidence.
  Does not contain deployment instructions or upstream patch copies.
-->

# Mastodon and Pleroma upstream review, 2026-11-23

The October 24 Mastodon and Pleroma review records supply the starting refs.
Both starting commits are ancestors of the respective freshly fetched heads.

| Project | Branch | Previous head, exclusive | Checked head, inclusive | Commits |
| --- | --- | --- | --- | ---: |
| Mastodon | `main` | `f045f6b43fa813564ddeaeffd8d7736e0ef19835` | `9bd703117f9945f9a3ac657ba045e2549898bfcc` | 382 |
| Pleroma | `develop` | `9edce3a0a65925268beca2d31968250cb8dd5717` | `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6` | 217 |

Pleroma has 52 first-parent commits and 58 merges across the range. Its
`stable` head `762058f2c5c0fa28aec13132bccd1ce454b9ff7a` is already reachable
from the checked `develop` head.

The [commit inventory](UPSTREAM_MASTODON_PLEROMA_COMMITS_2026-11-23.tsv) lists
all 599 revisions, their changed areas, first-parent membership and upstream
links. Mastodon's changes center on its 5.0 interface, Rails internals,
translations and dependency maintenance. Pleroma's first-parent changes
cover federation, search, timelines, media, OAuth, moderation and transport.
The dispositions below come from selected patch and local source comparisons.
The inventory records metadata for the complete range.

## Adapted in Unfathomably

| Upstream | Local change |
| --- | --- |
| [Mastodon #41633](https://github.com/mastodon/mastodon/pull/41633) | Follows page requests exclude direct visibility using the local API filter. The timeline selector also excludes direct posts already present in Redux, including streamed entries. The Messages timeline keeps those posts. |
| [Pleroma #8018](https://git.pleroma.social/pleroma/pleroma/pulls/8018) | Preview generation recognizes animated WebP after the bounded download. Regular previews use the signed media URL, while explicit still previews select the first frame in the existing ImageMagick sandbox. Valid animations do not enter the failure cache. |
| [Pleroma #8044](https://git.pleroma.social/pleroma/pleroma/pulls/8044) | A stored Block and its Undo share the outgoing block policy. Unblocking still completes locally. |
| [Pleroma #8010](https://git.pleroma.social/pleroma/pleroma/pulls/8010) | A cleared instance proxy setting selects the default route in the adapter and middleware. Nonempty malformed routes still fail before connection selection. |
| [Pleroma #8051](https://git.pleroma.social/pleroma/pleroma/pulls/8051) | A Move refreshes a known remote destination once when the cached profile lacks the source alias. The refreshed actor ID must match the requested destination, and the alias is checked before moving followers. |
| [Pleroma #8019](https://git.pleroma.social/pleroma/pleroma/pulls/8019) | The object age policy can move existing recipients from one addressing field to another. Direct and followers-only posts keep their audience when delisted. |
| [Pleroma #8042](https://git.pleroma.social/pleroma/pulls/8042) | ActivityPub C2S outbox posts share the per-user status-action limiter; emoji reaction create/delete also use a per-status bucket. The native BE expresses these as its own controller plugs and limiter calls. |
| [Pleroma stable `48ec8518a`](https://git.pleroma.social/pleroma/pleroma/commit/48ec8518a) | The HTTP wrapper keeps a normal close error while discarding truncated response bytes returned by Hackney. |

## Local equivalents and deliberate differences

- Mastodon's configured poll option length is already passed to the input by
  the FE poll form. Partial attachment metadata is normalized at the schema
  boundary. The native composer already checks composition state and the
  browser's IME key fallbacks. [Poll limit](https://github.com/mastodon/mastodon/pull/41713)
  [IME helper](https://github.com/mastodon/mastodon/pull/41628)
- Mastodon's schema.org work overlaps the existing JSON-LD provider.
  Its redirect-route format guard covers a Rails route family absent from
  Unfathomably. FEP-7aa9's `featuredCollections` context term accompanies a
  wire field the local actor serializer does not emit. [Context term](https://github.com/mastodon/mastodon/pull/41728)
  [Redirect format](https://github.com/mastodon/mastodon/pull/41761)
- Pleroma's same-key concurrency fix overlaps the existing scoped in-flight
  lock. The local response cache and active-active topology determine reuse
  across nodes. Replaying the response from another node needs its own
  qualification. [Idempotency](https://git.pleroma.social/pleroma/pleroma/pulls/8066)
- The local AdminAPI resolves all requested users before any deletion, and
  notification filter evaluation already handles missing content. Rich media
  already skips quote fallback links. The activity renderer has bounded
  attachment type inference and a missing-parent path for boosts.
  [Admin deletion](https://git.pleroma.social/pleroma/pleroma/pulls/7999)
  [Notification filtering](https://git.pleroma.social/pleroma/pleroma/pulls/8023)
  [Quote fallback](https://git.pleroma.social/pleroma/pleroma/pulls/8004)
  [Boost rendering](https://git.pleroma.social/pleroma/pleroma/pulls/8062)
- Pleroma prefers the shared inbox for activities without blind recipients.
  Its patch retains the personal inbox when `bto` or `bcc` is present.
  Native routing also keeps the personal inbox for ordinary single-recipient
  delivery and has a same-origin fallback for compatible direct inbox
  failures. The shared route primarily saves requests during fan-out.
  [Shared inbox](https://git.pleroma.social/pleroma/pleroma/pulls/8029)
- Local transport already has per-origin cooldowns and IPv6 socket routing.
  Local JOSE, Certifi, SSL Verify Fun, Phoenix HTML and vendored Hackney are at
  or above the releases reviewed here. The endpoint uses Cowboy.
  [Cooldown](https://git.pleroma.social/pleroma/pleroma/pulls/8049)
  [IPv6](https://git.pleroma.social/pleroma/pleroma/pulls/8052)
  [Dependencies](https://git.pleroma.social/pleroma/pleroma/pulls/8055)
- The local ActivityPub router uses a shared OAuth scope plug and marks owner
  responses private. The upstream controller-local C2S plug does not need a
  second implementation. [C2S scopes](https://git.pleroma.social/pleroma/pleroma/pulls/8015)
- Pleroma #8033 requires a signed, fresh `Date` or `(created)` value, a signed
  body digest, and one `Date` header. The native BE already checks those
  properties. Its accepted signed-age window is 12 hours with five minutes
  of clock skew, versus Pleroma's defaults of two hours and one hour. No
  policy tightening was made without federation compatibility qualification.
  [Signature freshness](https://git.pleroma.social/pleroma/pulls/8033)

## Further comparisons

- The built-in search and Home query patches depend on Pleroma's specific
  indexing and join shape. Evaluate equivalent result ordering and query
  cost against the local PostgreSQL plans before changing either query.
  [Built-in search](https://git.pleroma.social/pleroma/pleroma/pulls/8040)
  [Home timeline](https://git.pleroma.social/pleroma/pleroma/pulls/7994)
- Pleroma's SMTP change maps to the installed gen_smtp adapter. The local
  Mua path already uses filtered CA trust. The gen_smtp path needs separate
  STARTTLS and implicit TLS qualification against the local hostname,
  trust-bundle and configuration contracts. [SMTP](https://git.pleroma.social/pleroma/pleroma/pulls/8054)
- Legacy OAuth token management still permits the existing authenticated API
  flow. A scope change needs coverage for the FE's token settings and for
  browsers and apps with previously issued tokens. Notification visibility
  also needs a follow-up covering local mentions, group posts, and the
  federation publisher, which shares recipient discovery.
  [Token scopes](https://git.pleroma.social/pleroma/pleroma/pulls/8013)
  [Mention visibility](https://git.pleroma.social/pleroma/pleroma/pulls/8022)
- Configurable image sizes and AVIF output and a direct YouTube oEmbed fallback
  would expand local behavior and need their own media or outbound-request
  qualification.
- Pleroma #8059's current-session marker and #8061's OAuth activity tracking
  overlap. The account-owned session list already reports last activity using
  an hourly conditional database update that is safe across active-active
  nodes. App-only client-credentials tokens are not in that account session
  list and have no current user-facing activity consumer, so their branch does
  not add a new tracking write.
  [Image sizes](https://git.pleroma.social/pleroma/pleroma/pulls/7997)
  [oEmbed](https://git.pleroma.social/pleroma/pleroma/pulls/8067)
  [OAuth activity](https://git.pleroma.social/pleroma/pleroma/pulls/8061)
- The October Mastodon tag-join plan and HTTP ML-DSA questions remain open.
  Mastodon now runs its ML-DSA tests on Ubuntu 26.04. That upstream result
  does not qualify Elixir actor-key parsing or the local HTTP signature path.
  [ML-DSA tests](https://github.com/mastodon/mastodon/pull/41453)

## Pleroma follow-up, 2026-11-24

- Pleroma #8042's final revision shares the authenticated user's
  `statuses_actions` bucket between C2S outbox posts and status actions, and
  adds a per-status bucket for emoji reaction creation and deletion. Media
  uploads remain outside this change. The BE implementation and focused tests
  are in the canonical backend; no FE change applies.
- CT141 Linux qualification passed formatting, warnings-as-errors compilation,
  and 142 focused controller tests. The corrected R80b release deployed
  social-b first, then social-a. Both nodes passed runtime and readiness
  checks, and their 1,857-path source manifests matched canonical BE. No
  migration or user-visible write occurred.
- Pleroma #8033 was reviewed and intentionally left without a source change
  because the native signature path already requires signed freshness data and
  body integrity. Its differing age and skew defaults remain a compatibility
  question, not an assumed hardening improvement.

## Pleroma #8059 current OAuth session, 2026-11-24

- Reviewed upstream commit
  [`ab8fae0b94c5b7695d6d94adf6697216b96363e5`](https://git.pleroma.social/pleroma/pleroma/commit/ab8fae0b94c5b7695d6d94adf6697216b96363e5).
  It exposes which OAuth token is being used by the current settings request
  and includes the last-active timestamp in the token response.
- The canonical BE adds an explicit current-token boolean and returns the
  activity timestamp in UTC. The FE honors the server field and falls back to
  its existing token-ID comparison when older backends omit it. The API
  continues to expose token metadata only; it does not return a token secret.
- BE formatting, warnings-as-errors compilation, and nine focused controller
  tests passed. FE `yarn check` and production build passed. The isolated test
  boot logged the known missing TzWorld data notice; no compiler warning or
  error was emitted.
- The R81 BE change is deployed on both nodes. FE release
  `uf-upstream-20261124-pleroma8059-r81-fe` is installed on social-b and
  social-a with the same pinned 1,982-file manifest. Direct on-disk checks
  pass for every manifest entry; direct and public HTTP checks pass for SPA
  routes, representative JavaScript, CSS and worker assets, and the instance
  API. Both nodes remain ready and the public health endpoint reports alive.
- The FE overlay did not restart the BE or run a migration. Both services
  stayed active with zero restarts. Planned drain windows produced 175
  readiness 503 notices on B and 161 on A; no other matching warning, error,
  5xx, static-miss, or controller-exception line was found. Scoped FE rollback
  archives remain on both nodes.

## Pleroma #8061 OAuth token activity, 2026-11-24

- Reviewed merge commit
  [`7d6c533ac0149e3a28633e2248a44be738f53261`](https://git.pleroma.social/pleroma/pleroma/commit/7d6c533ac0149e3a28633e2248a44be738f53261).
  It adds an approximate `last_active` timestamp to OAuth tokens and throttles
  writes to about once an hour.
- The useful account-session behavior is already adapted in canonical BE:
  authenticated user tokens update through a conditional SQL write, which
  prevents two nodes with stale reads from both writing. It leaves
  `updated_at` unchanged and treats database tracking failures as advisory.
  The FE shows that timestamp in the account-owned session list. This overlaps
  the #8059 session work, so it is one existing implementation, not a second
  feature or a new code change.
- App-only client-credentials tokens remain untracked. The current token-list
  API is scoped to a user account, so those tokens have no consumer in this
  session-management flow. No extra write path was added.
- Canonical and live-source SHA-256 values match for `token.ex`
  (`98f2c325e0f8d75eed08efb64f0d39e1a797994f6333028eb41b5b4eb8354862`),
  `o_auth_plug.ex`
  (`64f036a2e61141dc1a5278b24162c3325ad6d6a9031d96ddcf92bcdf23648c43`), and
  migration `20261123180000_add_oauth_token_last_active.exs`
  (`6fef582d5e584e5f4239e3f72f6723beb1560cad51b2ebdadd8ad74db16b4879`) on
  both social-a and social-b. Both BE services are active; direct readiness
  reports the expected node ID, version `3.9.0+unfathomably-be`, healthy
  database and cache, replicated media, and two connected nodes.
- No source code or migration changed in this review. No new build or test was
  run; the existing OAuth plug test covers hourly throttling, cross-node stale
  reads, and unchanged `updated_at`.

## Pleroma #8034 actor-boundary validation, 2026-11-24

- Reviewed merge commit
  [`ecd20c75872764ef48fd800a5ab84a5554ee124c`](https://git.pleroma.social/pleroma/pleroma/commit/ecd20c75872764ef48fd800a5ab84a5554ee124c).
  The upstream patch constrains fetched object IDs and actor-owned endpoint
  hosts. The native implementation already had a safe actor fallback and
  stronger canonical actor-key conflict handling, which were preserved.
- The adapted BE change checks same-host containment, verifies that a refetched
  object keeps its requested ID and actor, and validates remote actor-profile
  endpoints before import or Update side effects. It touches five runtime
  modules plus `CHANGELOG.md`, adding one actor user validator. This is an
  inbound federation boundary; no FE source change applies.
- Isolated CT141 qualification passed `mix format --check-formatted`,
  `MIX_ENV=test mix compile --warnings-as-errors`, and 25 focused tests; 48
  unrelated tests were excluded. The retry included the compile-time CLI docs
  omitted from the first staging bundle. No production migration or
  user-visible write occurred.
- Release `uf-upstream-20261124-pleroma8034-r82` deployed social-b at
  `2026-11-24T17:32:34Z`, then social-a at `2026-11-24T17:35:19Z`. Both
  production compile and runtime checks passed. The 1,858-path source manifest
  on both nodes matches canonical BE at SHA-256
  `ea90669e0d7a14c91edb2a1c1aed54a9b5fa87e75217acdeccd21c4e95f218c3`.
  Services are active with zero restarts and two connected nodes. Compile and
  runtime logs have no warning/error matches; both post-start warning journals
  contain only `-- No entries --`.
- Direct API, profile HTML, and status HTML reads passed on both nodes. The
  status route returned HTTP 200. PostgreSQL remains in writer/streaming
  standby mode with the `social_b` slot active and about 2 ms replay lag. Five
  readiness samples over two minutes passed on both nodes, with public health
  alive throughout.
- The deployed FE remains unchanged on both nodes. Its `index.html` hash is
  `76e140d7bbbab4b7898ef3963fd086ed0d956e46ce1869037d6ce8cfc5402cff`; its
  service worker hash is
  `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.
  Scoped rollback archives remain on both nodes. Temporary deployment and
  isolated qualification files were removed after the logs were preserved.

## Pleroma #8062 status repeat rendering, 2026-11-24

- Reviewed merge commit
  [`750047fd12dcc16cc9f78257dd6a2fb8f538c40d`](https://git.pleroma.social/pleroma/commit/750047fd12dcc16cc9f78257dd6a2fb8f538c40d).
  The upstream renderer omits an Announce if its referenced post cannot be
  rendered, preventing an empty reblog shell.
- Canonical `StatusView` already requires a cached non-Tombstone object, a
  resolved actor, a surviving parent activity, reader visibility, and a
  successful nested render; otherwise it returns `nil`. The streaming race
  regression test deletes the parent activity and verifies that rendering
  skips the boost. The local path also avoids remote fetches during streaming.
- This behavior is already implemented with stronger local visibility and
  deletion checks. No BE or FE source changes, new test run, or rollout were
  needed for this review.

## Pleroma #8046 literal MRF domain rules, 2026-11-24

- Reviewed merge commit
  [`0157ade4d320f154c395ae6e3cf2dbc1495c819a`](https://git.pleroma.social/pleroma/commit/0157ade4d320f154c395ae6e3cf2dbc1495c819a).
  It escapes configured domain text before constructing MRF matchers and
  reserves wildcard behavior for a leading `*.`.
- The native matcher now preserves its IDNA normalization, escapes all domain
  text, and translates only the leading wildcard to an optional subdomain
  group. Malformed wildcard syntax remains literal and cannot introduce regex
  operators. Regression coverage checks literal dots and malformed patterns.
- The canonical changelog, MRF module, and focused test were updated. Formatting
  and whitespace checks passed. ExUnit was not run because Windows cannot build
  the locked Argon2 NIF in this setup and the isolated CT141 had no Elixir
  toolchain. Production compile and runtime qualification passed on both nodes.
- Release `uf-upstream-20261124-pleroma8046-r83` deployed B then A without a
  migration. Both nodes match the canonical 1,858-path manifest at
  `90d9a15cf85b9615b02bf3ac45850ac9e391e755294d7080efd0f6c177220a1d`, remained
  active with zero restarts, and passed readiness, API/status HTML, and the
  two-minute soak. Compile/runtime logs had no warning/error matches; warning
  journals contain only `-- No entries --`. PostgreSQL remained streaming with
  the active social-b slot and replay lag below 10 ms.
- No FE source change applied. Both FE artifact hashes were unchanged. The
  temporary staging directories were removed after verification; rollback
  archives remain on both nodes and pass checksum validation.

## Pleroma #8031 remote status search resolution, 2026-11-24

- Reviewed merge commit
  [`240bc1be1f0b00098994e03feb73e68f250ba8d0`](https://git.pleroma.social/pleroma/commit/240bc1be1f0b00098994e03feb73e68f250ba8d0).
  The upstream change makes remote status retrieval opt-in through
  `resolve=true`, limits it to the first page, and honors the instance's
  anonymous local-content policy.
- The canonical search controller already passes those options to the search
  backend, but both the PostgreSQL and Meilisearch paths ignored them when they
  resolved a URL query. `DatabaseSearch.maybe_fetch/4` now applies a shared
  fail-closed gate, and both backends pass their request options. Existing
  visibility and incoming ActivityPub validation remain in place. The FE's
  canonical search action already sends `resolve=true`; continuation links
  preserve the option and fallback pagination rebuilds it.
- The controller test now authenticates the positive resolution case and
  covers default resolution, `resolve=false`, a later offset, and anonymous
  resolution. The status-view URL test explicitly requests resolution.
  `mix format --check-formatted` and `git diff --check` passed. The focused
  ExUnit file was not run because the Windows test setup cannot build the
  locked Argon2 NIF.
- R84 stopped after applying its overlay because the Windows-generated full
  manifest used CRLF while production emits LF. Its guard restored social-b to
  the R83 source; rollback pins, source manifest, compile/runtime recovery, and
  readiness passed. The rollback archive was retained. R85 corrected the
  manifest bytes and deployed social-b at 2026-11-24T19:13:39Z, followed by
  social-a at 19:16:12Z. No migration ran.
- Both live 1,858-path manifests match canonical at SHA-256
  `4dc976eec5829f67cb6b798bce899ec8d50126515718cfb8c527b0b266e07d97`. Both
  services are active with zero restarts. Compile and runtime checks passed
  with zero warning/error matches. Direct API, profile, and status HTML checks
  passed, and five readiness samples over 120 seconds passed on both nodes.
  PostgreSQL is primary/streaming standby with the `social_b` slot active and
  replay lag below 30 ms. Final post-cleanup checks reconfirmed the full source
  hash on both nodes. R85 rollback archives remain and pass checksums.
- No FE source change applied. Both nodes retain FE `index.html` SHA-256
  `76e140d7bbbab4b7898ef3963fd086ed0d956e46ce1869037d6ce8cfc5402cff` and
  service-worker SHA-256
  `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.

## Pleroma #8045 permissive CastAndValidate options, 2026-11-24

- Reviewed merge commit
  [`2f9252c8587ed758d89e8ec8f5c36381f50dd574`](https://git.pleroma.social/pleroma/commit/2f9252c8587ed758d89e8ec8f5c36381f50dd574).
  The upstream plug omitted `cast_opts` on the first non-strict cast, which
  caused `replace_params: false` to be ignored for valid requests.
- The canonical plug had the same behavior. It now passes the options to the
  initial cast. The new focused test verifies original request params remain
  unchanged while parsed values are still available to OpenAPI consumers.
- Formatting and whitespace checks passed. The focused ExUnit run stopped
  before tests because `erlang.mk` could not launch `uname` while compiling the
  locked `:gun` dependency on Windows. Production `mix compile
  --warnings-as-errors` and the runtime check passed on both nodes. A read-only
  production-beam probe passed on both: strict mode was disabled in the probe
  process, the original string remained in `conn.params`, and OpenAPI private
  data retained the parsed integer.
- Release `uf-upstream-20261124-pleroma8045-r86` deployed social-b at
  20:04:32 UTC and social-a at 20:06:57 UTC; no migration ran. Both deployed
  1,858-path source manifests match canonical SHA-256
  `e26f4be5126fa2e68db5ff8a4ac5a2969f1e8e97145c914f888e5ff59a7839f1`.
  Both nodes ended active with zero restarts, ready with two connected peers,
  and passed API/profile/status HTML checks plus all five samples in a
  120-second soak. Compile/runtime warning and error matches were zero, and
  post-start journals had zero actionable warning lines. PostgreSQL remained
  primary/streaming with the `social_b` slot active and about 3 ms replay lag.
  Both rollback archives passed checksums; temporary staging was removed.
- No FE change applies. Both FE artifact hashes remained unchanged.

## Pleroma AVIF Accept quality, 2026-11-24

- Reviewed commit
  [`359a963c0a35b1c91b67112875768ad5d3240d6b`](https://git.pleroma.social/pleroma/pleroma/commit/359a963c0a35b1c91b67112875768ad5d3240d6b).
  The upstream media-proxy check parses Accept ranges and selects AVIF only for
  an exact `image/avif` range with a valid quality above zero and at most one.
  This prevents `q=0`, malformed values, invalid qualities, and unrelated text
  containing `image/avif` from selecting the AVIF representation.
- The canonical BE already has the shared bounded `Pleroma.Web.MediaType`
  parser and uses it for AVIF preview negotiation. Existing tests cover zero
  and malformed quality values and verify that JPEG remains the fallback.
  This behavior predates the current review; no additional source change,
  changelog entry, FE change, or rollout was required.
- The R86 canonical, social-a, and social-b manifests pin identical current
  hashes for the controller and shared matcher. This confirms the existing
  implementation is present in the deployed source on both nodes.

## Pleroma #7997 responsive image previews and AVIF, 2026-11-24

- Reviewed feature commits
  [`28cb5204d72b1b11c07d44578926b9168115eaf3`](https://git.pleroma.social/pleroma/pleroma/commit/28cb5204d72b1b11c07d44578926b9168115eaf3),
  [`227eeb631b53d0a5450f26e632b5b7aba34515c5`](https://git.pleroma.social/pleroma/pleroma/commit/227eeb631b53d0a5450f26e632b5b7aba34515c5), and
  [`3046dcad6de307da220882d486491f4de956a279`](https://git.pleroma.social/pleroma/pleroma/commit/3046dcad6de307da220882d486491f4de956a279),
  plus merge [`506fbf2a92cefba1d076066b84291bae8441dc65`](https://git.pleroma.social/pleroma/pleroma/commit/506fbf2a92cefba1d076066b84291bae8441dc65)
  for #7997. These cover configured image preview sizes, responsive attachment
  metadata, and optional AVIF variants. The fourth feature commit
  `359a963c0a35b1c91b67112875768ad5d3240d6b` was separately reviewed above and
  is not counted again here.
- Canonical BE already validates a maximum of three preview sizes within its
  1,600-pixel bound, strips unknown sizes before redirecting, and emits
  `pleroma.image_sizes` only for supported images with bounded known
  dimensions. The API schema describes the same fields. Optional AVIF uses
  the existing FFmpeg/rav1e sandbox with one encoder thread, bounded scratch
  and output, and a timeout; only smaller configured variants use AVIF.
- Canonical FE validates these values and creates `srcSet` candidates only
  from same-origin, same-path preview URLs. The live entry and media-gallery
  assets on both nodes match the canonical FE build and retained artifact
  manifest; the live gallery bundle contains the `image_sizes` code path.
  R86 BE source manifests also match the canonical media proxy, attachment
  serializer/schema, and transform helper on social-a and social-b.
- Both nodes directly returned ready state with two connected peers. No source
  changes or additional rollout were needed for this already-deployed feature.

## Pleroma feature-branch commit reconciliation, 2026-11-24

The prior audit counted the PR merge commits and their adaptations. This
reconciliation adds fourteen feature-branch commits whose behavior was already
reviewed, plus one branch-sync merge. It does not count the PR merges again.

- #7994 Home timeline: `07e3378f945112b5decc1fb42fd9658378cc7730`,
  `810734db2e07cb91be337707ca8fe2d0d0662b14`.
- #8067 YouTube/oEmbed: `cfa65677f25c6d5bda0b5d74fc93a31e6b0100dc`,
  `b8cd1a513fd01f5bbc425d25c6a211ebbb36aa10`,
  `055db60066872dd96c5f631c25799fabfca4eb0f`,
  `3161913e6c5d7bb0b3a73d8d846c9375005b48f0`,
  `c762bb86806454082c4ee90bed55e65afb469af4`.
- #8072 Link attachment filtering: `9305e1c7b2c0ddfbe7158f165048a94f9dba4960`,
  `42fd6c38019370cd67ae44684e6193e98fa569f7`,
  `a4c62154dfd2e8453264d4efe8ff1914855497e5`,
  `d123579cdf79ad466c9a63f00a1daebd71270761`,
  `374e23adab7e587dba02144133f375a6a5049b8e`,
  `01e99fb92929eefff1c0679c35b28850bd20953c`.
- #8018 animated WebP: `662cabbc0513fb99cd825702cd958f9fe54fb772`.
- Branch synchronization only: `cb7381ae8a4cbf5b5fdfba32c24f8c827b100693`.
  This two-parent merge has 873 changed paths and adds no behavior beyond the
  already-reviewed #7997 preview series.

The matrix follow-up contains the per-commit dispositions. Canonical BE source
pins for HomeTimeline, StatusView, MediaHelper and the media proxy controller
match social-a and social-b; both nodes returned ready with two connected
peers. The #8067 parser modules are covered by the earlier two-node release
receipt. These features are already implemented and deployed, so this
reconciliation needed no source change, new test run, or rollout. No FE source
change applies.

The cumulative scope is 1,981 commits: 355 reviewed, 44 implemented, and 1,626
without a matched review receipt. Pleroma is 217 total / 59 reviewed / 25
implemented / 158 remaining. The 877 Discourse core non-ActivityPub commits
remain excluded; its three ActivityPub commits remain in scope.

## Verification

- Focused FE Vitest run passed 26 tests across four files. Targeted ESLint
  passed for the four changed FE files.
- Two standalone Elixir runs passed ten cases using actual source modules
  with stubbed HTTP, converter, actor lookup and framework boundaries. They
  exercised WebP format detection and frame selection, proxy routing policy,
  audience preservation and truncated transport errors.
- Mix formatting and Git whitespace checks passed for the changed sources.
- The Windows test build stopped at the Argon2 native link. The subsequent
  isolated Linux run compiled the pinned source and passed 300 focused
  backend tests, including the media controller, Move and Undo regressions.
  The deployed dependency lock was unchanged.
- Both canonical checkouts supplied the production rollout
  `uf-upstream-20261123-r1`, social-b first and then social-a. Both nodes
  loaded the same eight changed BEAM modules and served the same frontend
  artifact. Direct readiness, public asset checks, database replication,
  and scoped rollback archive checks passed. The older Rebased BE mirror
  retains its separate source state.


## Mastodon 42-commit review and FE rollout, 2026-11-24

The reviewed range is `fe9d1508663a3394ef28ad60afe80cc7fb04ac71` through `2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f`, 42 commits. The only missing behavior suitable for this codebase was Mastodon #41884: direct statuses could reach Home and account/profile timelines. The canonical FE selector now excludes direct visibility from those timelines, including streamed updates, while preserving the Messages timeline. The per-commit dispositions are recorded below.

| Commit | Disposition |
| --- | --- |
| [`e6f8d76912f002859414ec3cb8e7fc01097945a6`](https://github.com/mastodon/mastodon/commit/e6f8d76912f002859414ec3cb8e7fc01097945a6) | Useful transitive build-tool update: canonical FE currently resolves Terser 5.51.2, but upstream 5.51.4 was published on 2026-11-20 and remains within `npmMinimalAgeGate: 1w`; defer until it passes the seven-day gate. |
| [`67485b11f8ae238e23e642d9608ef160aec5a03e`](https://github.com/mastodon/mastodon/commit/67485b11f8ae238e23e642d9608ef160aec5a03e) | AWS SDK change for Mastodon's Ruby backend; no matching BE dependency. |
| [`3053c6834533682e99dc4b15bf1488cba1e20f2b`](https://github.com/mastodon/mastodon/commit/3053c6834533682e99dc4b15bf1488cba1e20f2b) | Rails terms-of-service interstitial formatting; no corresponding page flow to adapt. |
| [`91678a56375cac041dfb5406149881b764b2eb15`](https://github.com/mastodon/mastodon/commit/91678a56375cac041dfb5406149881b764b2eb15) | Brakeman dependency update for Ruby security analysis; not part of the Elixir/FE toolchain. |
| [`862e94a3868ac748b3d5cfb7e09cfbc3dcc09960`](https://github.com/mastodon/mastodon/commit/862e94a3868ac748b3d5cfb7e09cfbc3dcc09960) | FASP capability index cleanup; this BE has no matching FASP capability table. |
| [`cfd3833dee3d3beaed3a11909c26abb3e9ea3017`](https://github.com/mastodon/mastodon/commit/cfd3833dee3d3beaed3a11909c26abb3e9ea3017) | Rails admin server-check button alignment only. |
| [`77f2460f9bac334d2aa860f71c61b49527172a09`](https://github.com/mastodon/mastodon/commit/77f2460f9bac334d2aa860f71c61b49527172a09) | SEO serializer test coverage only; no runtime change to port. |
| [`4f8647b16974392fbd92041f501666922bc2ce6c`](https://github.com/mastodon/mastodon/commit/4f8647b16974392fbd92041f501666922bc2ce6c) | Crowdin translation update only. |
| [`b42562d01a159ec53b3bc3a1e3f8f7e68eb706d2`](https://github.com/mastodon/mastodon/commit/b42562d01a159ec53b3bc3a1e3f8f7e68eb706d2) | FASP trending-content notification; the matching FASP publisher capability is absent. |
| [`1fecf72411572084834d90dcc8d3e4e01417c9f9`](https://github.com/mastodon/mastodon/commit/1fecf72411572084834d90dcc8d3e4e01417c9f9) | Mastodon Rails moderation-action workflow and admin views; no equivalent controller/view surface. |
| [`2867c62be410990a1998c7abb8a82defa0f5e6c5`](https://github.com/mastodon/mastodon/commit/2867c62be410990a1998c7abb8a82defa0f5e6c5) | JSDoc lint dependency update only. |
| [`12023c784087e61fc2f899761b551e822a3d206a`](https://github.com/mastodon/mastodon/commit/12023c784087e61fc2f899761b551e822a3d206a) | Removal of unused Mastodon CSS; no matching local CSS rule was identified. |
| [`bfdf6b239ec1ede1322a7899d1ab3fce0c463890`](https://github.com/mastodon/mastodon/commit/bfdf6b239ec1ede1322a7899d1ab3fce0c463890) | Composer language-detection improvements; the local composer has a different language flow and no compatible algorithmic change was identified. |
| [`b423c5a781d7f06a5852060f694653c0c48b7baf`](https://github.com/mastodon/mastodon/commit/b423c5a781d7f06a5852060f694653c0c48b7baf) | Account-warning rule feature tied to Mastodon's moderation model; no matching local admin action model. |
| [`172c61bad3b33bc40885e43ed612a1010d2331c5`](https://github.com/mastodon/mastodon/commit/172c61bad3b33bc40885e43ed612a1010d2331c5) | Boost-icon presentation update only. |
| [`7d79431c76041f7a0b9e1830832b7520dafd42d1`](https://github.com/mastodon/mastodon/commit/7d79431c76041f7a0b9e1830832b7520dafd42d1) | Removal of unused Mastodon branding SVG helpers; no runtime behavior to port. |
| [`c966204489332e54aa4156f1d5fd0965445f9c10`](https://github.com/mastodon/mastodon/commit/c966204489332e54aa4156f1d5fd0965445f9c10) | Rails admin dashboard breakpoint adjustment only. |
| [`985d8ac98fd532b33daabaed8313e736a19c5b5e`](https://github.com/mastodon/mastodon/commit/985d8ac98fd532b33daabaed8313e736a19c5b5e) | Rails admin server-rule control alignment only. |
| [`d0f2b735ffbee7d72f75983a36cd743b26a579c4`](https://github.com/mastodon/mastodon/commit/d0f2b735ffbee7d72f75983a36cd743b26a579c4) | Mastodon stoplight configuration consolidation; its circuit-breaker setup has no direct local counterpart. |
| [`b0c1591541027d4e09fd9ba0af16790f37772553`](https://github.com/mastodon/mastodon/commit/b0c1591541027d4e09fd9ba0af16790f37772553) | Safari feed-scroll fix; the local timeline uses different scrolling and pagination code, with no matching failure to reproduce. |
| [`ca5f31f39274ebb55cf2d2a81a6240f9519f8d1d`](https://github.com/mastodon/mastodon/commit/ca5f31f39274ebb55cf2d2a81a6240f9519f8d1d) | Ruby Bundler version update only. |
| [`471e8ce18ee47898e46f310862938582cbb1bf34`](https://github.com/mastodon/mastodon/commit/471e8ce18ee47898e46f310862938582cbb1bf34) | Suspended-user collection access guard; this BE does not implement Mastodon collection routes. |
| [`12cd067859bd716c3ab3eb0cb967b1651f07d0da`](https://github.com/mastodon/mastodon/commit/12cd067859bd716c3ab3eb0cb967b1651f07d0da) | Read More activation from the status wrapper is already handled by the local status-content wrapper. |
| [`0e3023d3f11722b191621a12c139d190c6e87346`](https://github.com/mastodon/mastodon/commit/0e3023d3f11722b191621a12c139d190c6e87346) | Deprecated collection alpha routes are absent locally. |
| [`4ce56428b8d4e772706c4f70b92def0a8a41c5dd`](https://github.com/mastodon/mastodon/commit/4ce56428b8d4e772706c4f70b92def0a8a41c5dd) | FEP-8b32 proof-forwarding review; local object validation already enforces its applicable integrity and containment checks, with no matching Mastodon forwarding path to port. |
| [`911c1ffd72750981de033ddb3d6c1144a2ceeffa`](https://github.com/mastodon/mastodon/commit/911c1ffd72750981de033ddb3d6c1144a2ceeffa) | Fix is limited to a Rails status-fabricator spec helper. |
| [`1d67692b8cde76b300500521613f2c93d7fa0f0f`](https://github.com/mastodon/mastodon/commit/1d67692b8cde76b300500521613f2c93d7fa0f0f) | Extractor and formatter specs only. |
| [`8cc6a5a0cbf77aad72030d4a837796461ac62a47`](https://github.com/mastodon/mastodon/commit/8cc6a5a0cbf77aad72030d4a837796461ac62a47) | VAPID-key serializer removal was not adopted; the field remains for existing client compatibility. |
| [`adfa19885094b2617384f2ac8d7d6bac99496f63`](https://github.com/mastodon/mastodon/commit/adfa19885094b2617384f2ac8d7d6bac99496f63) | RSpec example aggregation only. |
| [`67f3d7a3178e10f3428d954fa02c2f6713b5fa45`](https://github.com/mastodon/mastodon/commit/67f3d7a3178e10f3428d954fa02c2f6713b5fa45) | Mastodon preview-card typography only; no shared style rule to transplant. |
| [`917e46e7781efb0134b1daa69fcd811e1513f81f`](https://github.com/mastodon/mastodon/commit/917e46e7781efb0134b1daa69fcd811e1513f81f) | Rails filter-form enum wiring; the local filter UI already reads the normalized filter action from the entity. |
| [`06d8886a0fb7998c78e20fcc1fddb7d548657e7e`](https://github.com/mastodon/mastodon/commit/06d8886a0fb7998c78e20fcc1fddb7d548657e7e) | Logged-out signup visibility is already driven by the server's registration settings. |
| [`1ca4f311949d5ff5e5abb7bce3374ce02c88d2c6`](https://github.com/mastodon/mastodon/commit/1ca4f311949d5ff5e5abb7bce3374ce02c88d2c6) | Duplicate-key prevention is already covered by the local scheduled-status serializer's explicit field allowlist. |
| [`f29b5c994684fabc93a0229b9a6888cb3d2f4057`](https://github.com/mastodon/mastodon/commit/f29b5c994684fabc93a0229b9a6888cb3d2f4057) | Terser enum-list simplification only; no behavior change. |
| [`f6fda9c07f775cdf8abf2829868ca374e2e42029`](https://github.com/mastodon/mastodon/commit/f6fda9c07f775cdf8abf2829868ca374e2e42029) | Mastodon actor-username constant extraction only. |
| [`40baea127ddc4dd23db282719eaa965d9650a16d`](https://github.com/mastodon/mastodon/commit/40baea127ddc4dd23db282719eaa965d9650a16d) | **Implemented:** exclude `visibility=direct` from Home and account/profile timelines, including streamed updates; leave Messages available to participants. |
| [`fba286277836b1f5147da2f8ba9e35ed2be963ea`](https://github.com/mastodon/mastodon/commit/fba286277836b1f5147da2f8ba9e35ed2be963ea) | Mastodon minimized-composer color and close-confirmation behavior; no matching local minimized-composer state transition. |
| [`1443fdd6e9834f5c5570780e075f68bd0e021978`](https://github.com/mastodon/mastodon/commit/1443fdd6e9834f5c5570780e075f68bd0e021978) | Broadcast-relay feature; there is no matching native relay-management feature to adapt. |
| [`281c17ad4fbe75ef4d3e885fa7792a6e9633c980`](https://github.com/mastodon/mastodon/commit/281c17ad4fbe75ef4d3e885fa7792a6e9633c980) | Rails relay-admin page styling only. |
| [`fe8cba968a2ed58883a8f694175287bea1f75982`](https://github.com/mastodon/mastodon/commit/fe8cba968a2ed58883a8f694175287bea1f75982) | Lockfile maintenance only. |
| [`49ece696cef442dd02a48bba00275ab57ed09b82`](https://github.com/mastodon/mastodon/commit/49ece696cef442dd02a48bba00275ab57ed09b82) | Rails branding-page alignment only. |
| [`2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f`](https://github.com/mastodon/mastodon/commit/2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f) | Intl.DurationFormat polyfill update; no matching local duration-format API call path required a port. |

### FE change and qualification

- Canonical FE changed `src/selectors/index.ts` to filter direct statuses for `home` and all `account:` selectors. The Messages timeline is unaffected. The focused selector test verifies direct statuses are excluded from Home and account timelines and remain in Messages. The same selector processes IDs added by both pagination and stream updates.
- `src/selectors/status-hydration.test.ts`: 20 tests passed. Targeted ESLint, `yarn check`, `yarn install --immutable`, and production build passed under Node 26.12.1. Yarn reported the existing peer-range warning for `eslint-plugin-import`; the locked install and lint completed successfully.
- Build artifact: 1,987 files / 42,624,878 bytes. Archive SHA-256 `9c66864eebb2f29d21b9c1263ec347e54860ffd899d48607fd58c76ca5d8ab03`; artifact manifest SHA-256 `4822e6133f77136fc252142fad447e6a51b73b458e0ef533abc277daa4080db7`. Install delta SHA-256 `25c582c188f22c7ca5c5b3c09a2ca88bfcb4952b60313b82c39438c299c88316`, with 801 additions and 264 replacements. The generated `report.html` was excluded because it is a build diagnostic. The existing live report and local `changelog.txt.codex-pre-bonfire-20261021` were preserved.

### HA rollout receipt

- Release `uf-upstream-20261124-mastodon41884-r87` rolled social-b first, then social-a. Each node has a scoped rollback archive at `/var/backups/unfathomably/uf-upstream-20261124-mastodon41884-r87-fe/rollback.tar.gz`.
- social-b rollback archive SHA-256: `819fb382ef09f8e2a4abe606700aff7b7038d5f66a9a7b557315a474f676ecb6`.
- social-a rollback archive SHA-256: `d5b476a0565f5bf0f3c2c4955b4a2d4395f85e6cf70428c297dedb00ccda1503`.
- Both nodes have static `index.html` SHA-256 `3d8e5bd0f877923d0a5077a545effa4b129c0b031c411121e464d6ecd3938f34`, entry bundle `packs/index-CXLRR-ut.js` SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153`, and unchanged `sw.js` SHA-256 `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`. Direct root and `/settings/preferences` return rendered HTML that references the new entry. The public root and deep route return HTTP 200; public JS and service worker return HTTP 200 with `text/javascript` and matching hashes.
- Final `/readyz` on A and B returned `ready`, `connected_nodes: 2`; public `/healthz` returned `alive`. No backend restart or migration was performed. During the planned drain window, A logged 301 and B logged 756 `readyz` 503s. Both 15-minute log windows had zero other 5xx, HTTP 500, static-file misses, `[error]` entries, or controller errors.
- The per-node staging and helper files were removed after final hashes and rollback archives were confirmed. Both rollback archives remain retained and checksum-verified.

As of 2026-11-24, official Mastodon `main` and Pleroma `develop` still point to the checked heads `2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f` and `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6`.

## Fedify WebFinger deadline warning and R88 rollout, 2026-11-25

Four fresh Fedify commits were reviewed: `96e20295e2f163a8b16f96c49c80a94a97b4412a` covers a timeout across DNS, redirects, fetch, and body reads; `58917f729f27f48e2747ea7d2ffd0896ca9ccf45` makes internal deadline expiration observable as a warning; `d9d647043a4d8cf0c2fd796c2652d5200987783c` bounds cumulative alias checks; and `e77e0fd4d0dd80bbb3cec48fbc3ee5ac14a4cca3` tests cancellation through fetch and body streaming.

Local WebFinger already uses a single 10-second deadline across discovery and delegated verification. Its owned lookup worker is killed on timeout and monitors caller death. We do not enumerate arbitrary JRD aliases, so the cumulative alias-loop change does not apply. One small observability gap did apply: the timeout kills the worker before its inner log runs. `WebFinger.finger/2` now logs a generic warning with `timeout_ms` only, then returns the existing `{:error, :timeout}` result. The deadline test asserts the warning. There is no frontend change.

`mix format --check-formatted` passed. The focused ExUnit test could not run on Windows because `erlang.mk` invoked Unix `uname` while rebuilding vendored Gun. Both production nodes completed `MIX_ENV=prod mix compile --warnings-as-errors` and the runtime selector check.

Release `uf-upstream-20261125-fedify-webfinger-r88` rolled social-b first, then social-a. The canonical files and both nodes match: `CHANGELOG.md` SHA-256 `d3631d9b662a59a41cde9f771b31d5175dc062ab15e84091f8ab2636deb33c4a`; `lib/pleroma/web/web_finger.ex` `617e4378d606942e2236b282d6cee1077c4672d3e408606f2187bf4100327914`; `test/pleroma/web/web_finger_test.exs` `6f37e686fd9b73926e0527e738df0290987565468be77db69b9811f1c2e95e92`. Both services are active with `NRestarts=0`; `/readyz` reports two connected nodes with healthy checks, and public `/healthz` is alive. Warning-level journals since startup are empty. No migration was run. Scoped rollback archives remain under `/var/backups/unfathomably/uf-upstream-20261125-fedify-webfinger-r88/`.

The earlier Pleroma branch-commit reconciliation mapped 15 distinct SHAs to already-reviewed PR-level patches. Those entries are valid cumulative SHA dispositions, but they were not 15 fresh patch reviews and should not be described as such.

## Fedify portable verifier and sponsor metadata, 2026-11-25

Three additional fresh Fedify commits were reviewed. `88cf3af2120d8bd43d38ff95f3b7d438e43c4822` changes sponsor listings only. `ac050b058f70729c1eb350c7817ad14f30c02766` adds an `@fedify/lint` rule that detects vocabulary-object clones used for dereferencing without a portable-object verifier. `119852c8163e58656f36f5c65948d9f2d8b7598e` adds verifier support and a warning when Fedify's generated vocabulary clone drops its default verifier.

The verifier behavior is specific to Fedify vocabulary classes and FEP-ef61 portable-object dereferencing. The BE source has no `ap://` portable-object path or vocabulary clone API. FE `Request.clone()` and `Response.clone()` calls use the Fetch API and do not carry ActivityPub verifier state. The lint rule also targets Fedify's TypeScript vocabulary classes. No corresponding BE or FE change applies, and no code or tests changed in this review batch.

Current upstream heads were checked against official sources: Mastodon `main` is still `2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f`; official Pleroma Forgejo `develop` is still `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6`; Fedify `main` is still `14c2c26aac3ff55e2c861221dd9cab5650215478`. There were no new Mastodon or Pleroma commits since the saved source check. The GitHub Pleroma mirror is stale; the official source is Forgejo.

The portable-verifier batch described above adds three fresh reviews and no implementations. At that checkpoint the matrix was 2,023 / 407 / 46 / 1,616. Pleroma was 217 / 59 / 25 / 158 (42.4%); Fedify was 499 / 30 / 9 / 469 (30.0%); Mastodon was 459 / 102 / 2 / 357 (2.0%).

## Fedify backfill origin security fix, 2026-11-25

Freshly reviewed `3678d3d21a624393fc33a55a954ee1303c702203`, the fix associated with [GHSA-x58x-xx7h-7rh4](https://github.com/fedify-dev/fedify/security/advisories/GHSA-x58x-xx7h-7rh4). The patch stopped backfill from trusting cross-origin embedded objects: it changed dereferencing accessors from `crossOrigin: "trust"` to origin checking and made the loader discard returned objects whose declared ID origin differs from the requested IRI. Its documentation also states that backfilled objects remain unverified until authenticated.

The canonical BE backfill worker accepts bounded same-origin outbox and item IDs, does not ingest inline object bodies, and queues ordinary remote-fetch jobs. `Pleroma.Object.Fetcher` applies containment against the requested ID, and its tests reject objects with mismatched actor origins. The applicable trust boundary is already enforced locally, so no BE or FE adaptation applies. This SHA is new; the three previously recorded Fedify backfill-origin commits were not reopened. No code changed, so no source tests or deployment were run.

This adds one fresh Fedify review and no implementation. Current scope is 2,023 commits: 408 reviewed, 46 implemented, and 1,615 without matched review dispositions. Pleroma is 217 / 59 / 25 / 158 (42.4%); Fedify is 499 / 31 / 9 / 468 (29.0%); Mastodon is 459 / 102 / 2 / 357 (2.0%). The 877 Discourse core non-ActivityPub commits remain excluded; its three ActivityPub commits remain in scope and were not reopened.

## Pleroma #8066 idempotency and #7999 admin-delete contract, 2026-11-25

Two previously undispositioned Pleroma PR patches were reviewed. PR #8066 contains `150c92ad2822a43df8ba401aab6a517bb9ff672c` (claim the key under a lock), `b28b1071990c54377a3c2aa1f7485e97c64fd477` (reject duplicate operations while the first request is in flight), and merge `12af7e6501f0a1e357207b24870b8a042bb9eac7`. PR #7999 contains `ae847527524fbb93e0c19f7dea63a2b3872d17ed` (return 404 for an unknown nickname), `9ad5229e6b0d119133e92642d1df5032dae15f10` (simplify the unknown-name check), and merge `a63a2c90eba4221a52bd36033152b0243219ac84`. All six SHAs are in the fixed Pleroma inventory and had no prior review receipt. These are two fresh patch reviews and six per-SHA dispositions. The previously reviewed PRs #8069 and #8071 were not reopened.

For #8066, the upstream change atomically claims a scoped key before running the request, returns 409 for concurrent use, and leaves completed-response replay unchanged. Canonical `Pleroma.Web.Plugs.IdempotencyPlug` already obtains a cluster-wide `:global` lock for the scoped key, holds it through `before_send`, then checks or stores the cached response. Its test suite covers same-key concurrency and verifies a single request proceeds. No additional change applies.

For #7999, the upstream batch fails closed with 404 before deleting any users if one nickname no longer resolves. Canonical `Pleroma.Web.AdminAPI.UserController.delete/2` already performs that `nil` check before the role check and deletion loop. Its existing per-account deletion handling records only completed removals. The matching API operation did not advertise 404 and the focused controller test was absent, so canonical BE now declares the 404 `ApiError` response and tests that a known account stays active and no moderation entry is written when paired with an unknown nickname. The controller's runtime behavior was already present and was not changed. No FE change applies.

The canonical API operation hash after this edit is `1ae66fedb611db214c5c1b728e698e233a729b465fa051b7237281ecff1703cd`; the added controller test file hash is `0afe164f239415a457819e2bf6eddb662da18fe2720948f0e3b0d6ffe4fa73c8`. Formatting and whitespace checks pass. The focused ExUnit run did not reach test compilation: vendored Gun's `erlang.mk` attempted Unix `uname` on Windows.

No deployment was made. Before the new test, the canonical test-file hash was `850a7fe4ccb7333918132c69a9840300b91ed94315e4a1abd8a59366ede2df3c`; both live nodes had `22192be1c8029e1e1f6e2fd983cbfbfa2b7105e18f5c334077072e4b3be5a95f`. The existing canonical test tree already differs from live, so the required full source-manifest review is still needed before a safe rollout. The API operation's pre-edit hash matched both nodes at `0beb9bc8208efae5cb9ce869922b837e92156c35c3a3eaf62a9f516fa7d3248a`; the controller hash is `b013abc16caa491cd07cffd162e2657fcac679d452bc910b192a70374c91852c` on canonical and both nodes. The nodes were not touched, and R88 remains the active release.

Latest cumulative matrix (total / reviewed / implemented / remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 65 | 26 | 152 |
| **Total in scope** | **2,023** | **414** | **47** | **1,609** |

## Pleroma #7999 deployment R89, 2026-11-25

The review checkpoint's "No deployment was made" note above records the state before parity qualification. The reviewed deployment completed afterward as `uf-upstream-20261125-pleroma-admin-delete-contract-r89`, social-b first and then social-a, without a database migration.

The runtime delta is limited to `CHANGELOG.md`, `installation/pleroma.nginx`, and `lib/pleroma/web/api_spec/operations/admin/user_operation.ex`. Their canonical hashes, matching on both live nodes, are respectively `dc19d6322fd9f9e37cd1b0491037b43a3ab2ff40e57fab2bc96bd810ad0f7971`, `2dd90d8047743a848bfaf67ec052466efdab555e3c3ad7a3120ebcbd61006570`, and `1ae66fedb611db214c5c1b728e698e233a729b465fa051b7237281ecff1703cd`. The OpenAPI operation documents the existing fail-closed 404 behavior, and the same schema also describes nullable admin-user emails. The regression test is present in canonical BE but was excluded from the production overlay.

Both nodes passed production compilation with warnings as errors and the runtime selector probe. Final direct readiness is HTTP 200 on each node with two connected peers, healthy DB, replicated media, drain and cache state. Services have zero restarts; warning-level journals since their R89 starts are empty. Public health, the application root, `/api/v1/instance`, the root JS bundle, a local profile and a public status returned successful responses on both nodes. PostgreSQL is streaming async from `18/main`, and the `social_b` slot is active. The scoped rollback archives passed checksum verification: social-b `71fe7bce047710b05e4b4a23524fb75dee0770d31d63aa34946c49122d1c1721`, social-a `4b808a5e9f5661ccfcd027ff8f7f20a4e8fe8e0ed0e1b6868f92408c862366f7`.

The focused ExUnit regression did not run because the Windows/Cygwin toolchain failed to link `argon2_elixir`; no assertion ran. No frontend source change applies to these Pleroma reviews; the already-deployed frontend root and JS entry remain available on both nodes. This deployment does not change review totals. Current cumulative matrix remains 2,023 total / 414 reviewed / 47 implemented / 1,609 remaining, including Pleroma at 217 / 65 / 26 / 152.

## Pleroma #8030 peer-list review and rollout R90, 2026-11-25

This was one fresh PR patch review, not a repeat review of Discourse or earlier Pleroma commits. The five branch commits are `8e3404a239415e95be53f8f38e4e3f331ca56789` (record a new remote actor host), `db11e5e790eb255742155a806652e2732cf841ca` (backfill existing actor hosts), `e8f238359f6a35a34094dfd5f02a653048c22c6e` (read peers from `instances` and refresh less often), `958166589ef5a77f0274e2f5b5cb76273ed940ac` (exclude the local host), and `1849356abe698cee3c9590944d3883e1758aafc1` (repair known actors on refresh). Merge `160c5c8f7d791db53781c9733aafb2867cb02e4b` is the sixth SHA disposition. All six are in the fixed inventory and had no earlier receipt.

Canonical `Pleroma.Stats` already avoids rescanning every remote user's nickname for each peer refresh. Its recursive CTE walks the indexed nickname-host expression, and the configured stats interval is one hour. The `instances` table also receives hosts from object fetching, reachability, and RSS discovery, so using it as the peer list would broaden host semantics. The migration, five-minute interval, and split-domain AP-ID host behavior were not adopted. One defect did apply: a locally hosted protocol mirror can be stored as a remote account with this server's host in its nickname. `Pleroma.Stats.remote_peer_hosts/0` now normalizes and excludes `Pleroma.Web.Endpoint.host/0` before `domain_count` is calculated. This adapts `958166589ef5a77f0274e2f5b5cb76273ed940ac`; a focused regression case and changelog line were added. No FE source change applies.

`mix format --check-formatted` and `git diff --check` passed. The focused ExUnit attempt did not reach assertions: Windows `mix.ps1` could not run `uname` while vendored Gun's `erlang.mk` compiled, and the test DB was not used.

Release `uf-upstream-20261125-pleroma-peer-self-filter-r90` rolled social-b before social-a without a migration. Both production compiles passed with warnings as errors, along with the runtime HTML-selector probe. Each node's 1,858-entry deployable-source manifest matches canonical. Both are ready with two connected nodes, healthy database and replicated media, zero restarts, and no startup warnings. PostgreSQL is streaming async with the `social_b` slot active; B's receiver is streaming.

The direct peer endpoint returned 30,134 hosts on each node, matching `domain_count`; `social.fbxl.net` was absent. `/`, `/api/v1/instance`, a local profile, and a public status returned 200 on both. The profile contains its account identity and ActivityPub alternate link. Both nodes returned the live frontend entry `index-CXLRR-ut.js`, SHA256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153`. Public health is alive. R90 staging was removed after verification.

Released hashes are `stats.ex` `7cb9e4134120bf6d61b769acb1fd161ed1904147817b207b97d4a21079ce946f` and `CHANGELOG.md` `fe712f76ea1b78505a8356df005856272a71b99a44a07124f0c989f4b69595c7`. The test file remains canonical-only, hash `c47cd1c95675af69cc344bfd224948aa2c1c07c15f5d8404eab3a515bc43eac8`. Verified retained rollback archives: B `94b19ee7aedfd754e97a42e7517bff9a1f1fcd6e85db9f42a8b893d9fb239ebf`; A `05c63652d194790a79e1a6d1a5824f8b71b19281f13415b593c463205fd6c693`.

Current cumulative scope is 2,023 total / 420 reviewed / 48 implemented / 1,603 remaining. Pleroma is 217 / 71 / 27 / 146 (38.0% yield), still the largest source of adaptations and the highest current yield. Fedify follows at 9 / 31 (29.0%). The three Discourse ActivityPub commits remain complete; the 877 Discourse non-ActivityPub commits remain excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 71 | 27 | 146 |
| **Total in scope** | **2,023** | **420** | **48** | **1,603** |

## Pleroma #8028 EXIF GPS filtering and startup correction R91, 2026-11-25

Reviewed [Pleroma PR #8028](https://git.pleroma.social/pleroma/pleroma/pulls/8028) once as a patch. Its ten branch SHAs and one merge SHA add 11 unique dispositions, not 11 patch reviews. The three Discourse ActivityPub commits remain closed; the 877 Discourse core commits remain outside scope.

| SHA | Review result |
| --- | --- |
| `addbf235461c4a0edbb4e82a8e68230f5de2559f` | Adapted supported-format GPS stripping. |
| `51800008ebdcb026d38a9b9ceb1bcbc7788f4942` | Adapted the ExifStripper dependency addition. |
| `55bf6b851d702979d40fa74a2356ae59e10faabc` | Adapted the 0.1.3 release update. |
| `d1deb9da4546ef27c426c0cd98e9dad6adbaaa7f` | 0.1.2 intermediate release, superseded by 0.1.3. |
| `e083a299c340096299184c71ec3056437690cd9c` | Documentation only; no separate behavior. |
| `ce8b2276c290240205a074fdc0771e8bf4b3db92` | No matching ConfigDB migration to make safe. |
| `bd6602f4ce939b5f7d3817cc276e10f73812467e` | ConfigDB migration does not apply. |
| `114d683683837c25cd0fbd2c789378583ff65478` | ExifTool remains needed for other formats and descriptions. |
| `df280b1d6b1bb76777b6f4092ca4e5fc373e25fa` | Instance generator does not apply. |
| `dd337b92f1b561c86b79f7491b08e068a3ac3a6f` | Existing filter alias is retained. |
| `3e9dc477c98f078989f3455242c1380f763aa554` | Merge only; no unique payload. |

The BE now uses ExifStripper 0.1.3 for GPS metadata in WebP, HEIC/HEIF, and AVIF uploads. The bounded parser preserves image data; ExifTool remains the path for other supported image formats, and SVG remains unchanged. Invalid or unreadable supported input fails closed. The feature is enabled in the effective upload filter list on both production nodes. The WebP and HEIC fixtures passed the standalone Elixir/ExifTool check, including idempotent second runs. The local ExUnit test could not reach assertions because the Windows Argon2 NIF link failed.

During the first R91 restart, B logged a startup-order fault from the previous R90 peer-filter change: `Pleroma.Stats` called `Endpoint.host/0` before Phoenix endpoint runtime state was available. The code now obtains the configured endpoint URL host from `Pleroma.Config`, with the default host used for tests. Production config probes on both nodes returned `social.fbxl.net`; the corrected starts produced no error-level journal entries. This correction is recorded separately from the #8028 review count.

Release `uf-upstream-20261125-pleroma-gps-stripper-r91-startup-fix` rolled B first and A second. Both nodes passed `mix deps.get --only prod`, `MIX_ENV=prod mix compile --warnings-as-errors`, and `build_scripts/unfathomably-runtime-check.exs`. There were no migrations. Final canonical/live hashes match on both nodes for `mix.exs` `e46545bc87bd53e1cb4625c055e999828ebd832875432c7693f79c585e360cf1`, `mix.lock` `fc15ed32a26e114c54a091c4fe6f2758a2fd4eb88293fdd39b2f88b4e611c060`, `lib/pleroma/upload/filter/exiftool/strip_location.ex` `b40b8cd61408e4cd8589f1c8fd871099ea617531bd651e702214707ee5929b87`, `lib/pleroma/stats.ex` `ac5629fa18b5ebdbe838239c5f4859e8840c9546e744241349fe8b949e9d30f2`, and `CHANGELOG.md` `ae0520a2e09e485b1af484b33ccb3e93f84bed9305b209867c8d957f0b9571fc`.

Both direct `/readyz` responses report the correct node, two connected nodes, healthy DB/cache/drain, and replicated media. Both services are active with zero systemd restarts. Direct `/`, `/api/v1/instance`, a local profile route, and a public status route return 200 on each node. Each root references `/packs/index-CXLRR-ut.js`; the JS asset hash is `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on both. Public health, root, and instance routes pass. PostgreSQL remains streaming async to social-b with the `social_b` slot active. No frontend source change applies; the existing frontend works on both nodes.

Scoped rollback archives remain on the hosts. B's original R91 preimage SHA-256 is `236de0fa134a42801026791bebd8a89ecfc83f32f476539d956791f3e9dc1950`; B's pre-startup-fix state is `09bb49fa4d60cfffa606975617bfbd0337f1dce5a197c54358dc1c19709000e6`; A's preimage is `a69a3a78bac4ca3928fa4bc5a907250100a1adbead039d386e81fb1df19a3e89`.

## Mastodon receipt correction and Pleroma #8054, 2026-11-25

The fixed Mastodon TSV ends at 9bd703117f9945f9a3ac657ba045e2549898bfcc, while the current main head is 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f. The 77 commits between them are already covered by the prior 30-commit interval, five-commit head extension, and 42-commit review. They are not new work. This turn redundantly fetched and reread the already-dispositioned 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f after checking only the fixed TSV. Do not count it again. The three Discourse ActivityPub commits remain closed.

Pleroma PR #8054 had already been assessed in the earlier inventory and was reopened unnecessarily in this batch. Its branch commits are 580e2363bd194fb589cd3fb86dbe0532459acab1 (SMTP TLS CA trust) and a45278646ad79348738c912bbb96d85df9003c47 (gen_smtp 1.3); merge commit a32fcee3f9b31567d9858a2b669f6ca6bc421c83 is mapped to that prior review. This was not a fresh patch review.

The patch fixes SMTP certificate validation for implicit TLS and STARTTLS on OTP 26+, routes CAStore options to the correct Swoosh transport setting, preserves administrator options, and supplies relay identity for STARTTLS. Canonical BE already has equivalent, stricter handling in Pleroma.Emails.Mailer: filtered CAStore options, TLS option blocklisting, DNS SNI, and certificate IP validation. mix.exs already requires gen_smtp 1.3, and mix.lock already pins 1.3.0. Existing mailer tests cover both TLS modes, bad CA and host rejection, IP relays, option overrides, and plaintext/no-TLS cases. No BE or FE source change was needed; tests were not rerun.

Read-only SHA-256 checks matched canonical and both live nodes for lib/pleroma/emails/mailer.ex (e495702c4301e92e1e9d33ea670f918ad69b6996eb356c56422407ecf195f1d9), mix.exs (e46545bc87bd53e1cb4625c055e999828ebd832875432c7693f79c585e360cf1), and mix.lock (fc15ed32a26e114c54a091c4fe6f2758a2fd4eb88293fdd39b2f88b4e611c060). No deployment was needed.

R92 added three commit-SHA mappings to the prior #8054 assessment, with zero fresh patch reviews and zero implementations. The separate Mastodon reread recorded above was also a duplicate and added no coverage. The cumulative matrix is 2,023 total / 434 reviewed / 51 implemented / 1,589 remaining. Pleroma is 217 / 85 / 30 / 132. Fedify is 9 / 31 (29.0%).

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 85 | 30 | 132 |
| **Total in scope** | **2,023** | **434** | **51** | **1,589** |

## R93 Pleroma SHA reconciliation, 503 cooldown deployment and review correction, 2026-11-25

No new PR patch was reviewed in R93. Eight inventory SHAs were mapped to existing PR-level assessments: #8004 quote fallback, d13000b2b9768449e9d0c09633e8b1d193b64018, 2c872cf4741a026562be9e5506adc63f8377c1c9, 0667705b773162f86ae4ddc6ceef200219e1d984 and merge b5726f673626ee9bbe3c63d658e0de5230032346; #8049 remote cooldown, 4070b7be21a28fa2f994483a5111922a9b363f73, b29d9d09810c58a1e48c85796d75283b74eb0ffb, 8ce283f966376409ec92160962f14ccf85018b8b and merge b1c51018a32240297c26f905e8483070b8419ec2. This adds eight SHA dispositions, not eight fresh patch reviews. #8004 was already covered by the local quote fallback. #8049's existing local equivalent cooled an origin after HTTP 429; this batch closed the remaining 503 response gap.

The redundant review audit found four rereads: Mastodon SHA 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f and Pleroma PRs #8054, #8049 and #8004. None adds fresh review coverage. Pleroma #7994 was skipped before fetching its patch because its prior disposition was found. The three Discourse ActivityPub commits were not reopened; the 877 non-ActivityPub Discourse commits remain excluded.

The local cooldown now records HTTP 429 and 503 responses by bounded origin, preserves the refusal status for cached responses, caps cooldowns at one hour, and can use a numeric X-RateLimit-Reset value when Retry-After is absent. The three changed canonical BE files are CHANGELOG.md, lib/pleroma/http/remote_cooldown.ex and lib/pleroma/tesla/middleware/remote_cooldown.ex. No FE source change applied. mix format passed. Tests were not run. Local compilation could not start because vendored Gun's build script requires Unix uname; production compilation and runtime checks passed on both HA nodes.

Release uf-upstream-20261125-pleroma-503-cooldown-r92 deployed social-b first at 2026-11-25T09:21:52Z, then social-a at 2026-11-25T09:26:18Z. Each node passed MIX_ENV=prod mix compile --warnings-as-errors and build_scripts/unfathomably-runtime-check.exs. No migration ran. Both readiness endpoints report the correct node ID, two connected nodes, healthy database and replicated media. Public /healthz is alive. Both canonical/live 1,858-path source manifests match at eb92c9be8e26a8e8923b0d2e550a2cb087bff06dd9b2a3239ed77077f2d99d27. Each node's new service journal warning capture contains no entries. Rollback archives contain exactly the three replaced paths and remain at social-b SHA 6358cea9186c4411f9f7dc72eb85accc31cec8108442ffd1487ccdc67314cd87 and social-a SHA 56781fe6a48a2c0ce1d1878cbcc4cacc7b823ddee75b06ace530773560f7daef until the soak ends.

Direct frontend root requests returned HTTP 200 text/html on both nodes, and /api/v1/instance returned HTTP 200 JSON on both. The anonymous public timeline endpoint requires authorization and trends returned no statuses, so this batch did not identify a public status/profile pair for the selector-specific HTML check. No account or social data was written.

This batch adds eight reviewed SHA dispositions and one implementation, with zero fresh patch reviews. The in-scope matrix is now 2,023 total / 442 reviewed / 52 implemented / 1,581 remaining. Pleroma is 217 / 93 / 31 / 124.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 93 | 31 | 124 |
| **Total in scope** | **2,023** | **442** | **52** | **1,581** |

## R94 Pleroma #8052 IPv6-only host support, 2026-11-25

One new patch review assessed [Pleroma #8052](https://git.pleroma.social/pleroma/pleroma/pulls/8052). Branch commit `6f31149d21b2e7e39ff48df3dd8e28602fc3ac53` adds an IPv6 fallback for direct Gun connections to IPv6-only hostnames. Merge commit `ec6c522ba6324c07a2e2b4c1c8b2851bff5a00b4` is a second SHA disposition with no unique patch behavior.

The local BE retries once with `:inet6` only when a direct hostname connection receives Gun's `:nxdomain` failure. It keeps the existing TCP options, honors explicit family selection, and leaves IP-literal requests alone. Gun supervision is enabled by default so the failed connection can be shut down before retrying. This is adapted in `CHANGELOG.md`, `lib/pleroma/gun/conn.ex`, and `lib/pleroma/gun/connection_pool.ex`; no FE code change applies.

The initial read-only rollout helper had a field-name error in its Proxmox cluster-status check (`node` instead of `name`) and was invoked once inside the app container, where `pvesh` is unavailable. Both attempts stopped before mutation. The corrected and separately pinned R94b preflight passed before deployment. R94b deployed social-b first, then social-a, with no migration. Each node passed production compilation with warnings as errors and the runtime check. Both are active and ready with two peers, healthy database/cache/drain, and replicated media. The 1,858-path source manifest matches canonical on each node. Public and direct root HTML and `/api/v1/instance` return 200; the existing FE JS hash is identical on A, B and the public route. PostgreSQL is streaming asynchronously to social-b with its slot active. The R94 rollout receipt and rollback hashes are in [the matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r94-pleroma-8052-ipv6-only-host-support-and-ha-rollout-2026-11-25).

R94 adds two reviewed commit-SHA dispositions, one fresh patch review and one implementation. The matrix is 2,023 total / 444 reviewed / 53 implemented / 1,579 remaining; Pleroma is 217 / 95 / 32 / 122. No earlier patch was rereviewed in this batch. The three Discourse ActivityPub commits remain closed; the 877 non-ActivityPub commits remain out of scope.

## R95 Pleroma #8055 security dependency update, 2026-11-25

One new patch review assessed [Pleroma #8055](https://git.pleroma.social/pleroma/pleroma/pulls/8055): branch commit `9b7c59bc216749a1546fcc12524331af20e07bab` and merge commit `f71474b10bd9d9be525932a66b0a88432195c4b4`. The patch updates `ssl_verify_fun` and `phoenix_html` for [CVE-2026-117666](https://cna.erlef.org/cves/CVE-2026-117666.html) and [CVE-2026-117645](https://cna.erlef.org/cves/CVE-2026-117645.html).

The canonical `mix.lock` already pins `ssl_verify_fun` 1.1.9 and `phoenix_html` 4.4.0. Both versions include the upstream fixes, so this checkout needs no dependency or source change. The matching lock is already in the live source manifests on social-a and social-b; no deployment or test run was needed.

R95 adds two reviewed commit-SHA dispositions, one fresh patch review and zero implementations. The matrix is 2,023 total / 446 reviewed / 53 implemented / 1,577 remaining; Pleroma is 217 / 97 / 32 / 120. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r95-pleroma-8055-security-dependency-reconciliation-2026-11-25) for current per-project counts.

## R96 Pleroma #8047 context and API validation, 2026-11-25

One fresh patch review covered [Pleroma #8047](https://git.pleroma.social/pleroma/pleroma/pulls/8047). The reviewed branch SHAs are `b486a84fef3090e70eadb215f62a8474edcde1d6`, `c3fb297b895e8ea02a6f54f041e2a6b6858485de`, `58a6534a44f2cfc7214b915f2919374f70158fbf`, `88a9562a9b09bf7612b9e0c29eacf025e80a5a3e`, and `d601a94c693161bb8c371f4187a8f4a96f093bb5`. Merge SHA `23f9484a76a717c11b9f18f78be55090e35c4865` is the sixth SHA disposition; it adds no unique patch behavior.

The local context query now includes local-public replies only for local readers. Permissive API validation removes unexpected query parameters across bounded repeated passes, with a 20-retry cap. The shared Note fixups already run for incoming Questions. The existing static media-preview route does not redirect to the main host. For removed ConfigDB modules, no matching failure path was identified. Those three patch ideas need no change. No FE change applies. Source format and whitespace checks passed; ExUnit was not run.

R96c was deployed to social-b first at `2026-11-25T11:32:01Z`, then social-a at `2026-11-25T11:34:30Z`. Both production compiles passed with warnings treated as errors, the runtime HTML-selector check passed, and the 1,858-path source manifest matches candidate SHA-256 `eeda18bd9282ec8b1fd6859963fc1c49544cb0f6dda4b91de09fa65e096fec34`. Both nodes returned ready with two connected nodes and healthy database, replicated media, drain, and cache checks; direct and public health endpoints returned 200. No migration ran. The identical rollback archive SHA-256 on both nodes is `58e4fac8124241c02883258edea77b66b5ebbc299f887a52c36a2212a99b6a72`. No FE patch applies; the live JS entry hash matches across A, B, and public.

R96 adds six reviewed SHA dispositions, one fresh patch review and two implementations. The matrix is 2,023 total / 452 reviewed / 55 implemented / 1,571 remaining; Pleroma is 217 / 103 / 34 / 114. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r96-pleroma-8047-context-and-api-validation-2026-11-25) for the full project table and the disposition of each patch area.

## R97 Pleroma #8050 ActivityPub and Mastodon interop, 2026-11-25

One fresh patch review covered [Pleroma #8050](https://git.pleroma.social/pleroma/pleroma/pulls/8050), with four branch SHAs and one merge SHA. The data-URL proxy behavior was already covered by the local HTTP(S)-only proxy gate. The other three changes were adapted: markers use the existing Mastodon UTC date formatter; a signed Follow may omit the inbox owner from its address fields only when its object targets that recipient; and a single JSON-LD emoji tag object is normalized before embedded-list casting. No FE source change applies. Format and whitespace checks passed; ExUnit was not run. The R97 rollout receipt and full project table are in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r97-pleroma-8050-activitypub-and-mastodon-interop-2026-11-25).

Corrected R97d rolled out social-b first at `2026-11-25T12:31:33Z` and social-a at `2026-11-25T12:34:16Z`. Both production compiles, runtime selector checks, and full source-manifest comparisons passed. Each node is active with zero restarts and ready with two peers; direct and public application endpoints returned 200, and the existing live FE JS hash matches on both nodes and public. The two-minute readiness soak passed. No migration ran. Rollback archive hashes and full deployment evidence are recorded in the matrix follow-up.

R97 adds five reviewed SHA dispositions, one fresh patch review, and three implementations. The matrix is 2,023 total / 457 reviewed / 58 implemented / 1,566 remaining; Pleroma is 217 / 108 / 37 / 109.




## R98 Pleroma #8043 per-status action rate limit, 2026-11-25

Reviewed [Pleroma PR #8043](https://git.pleroma.social/pleroma/pleroma/pulls/8043) once from the official patch. Branch commit 53b79781da17606afde107f46f552d63d6bb3470 changes the favourite and reblog rate-limit selectors from atom to string keys; merge commit 9e7bfbe16b0d3fd11ece0f388d2d7b99a5ee4b25 adds no unique behavior. The upstream bug requires replace_params: false, which leaves string-keyed request params. Canonical StatusController uses Pleroma.Web.ApiSpec.CastAndValidate without that option, and pinned OpenApiSpex defaults to replace_params: true; the reported mismatch is not present locally. No BE or FE source change applies. No test was added or run, and no deployment was needed.

This adds two SHA dispositions and one fresh patch review, with zero implementations. The current matrix is 2,023 total / 459 reviewed / 58 implemented / 1,564 remaining; Pleroma is 217 / 110 / 37 / 107. The full project table is in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r98-pleroma-8043-per-status-action-rate-limit-2026-11-25).




## R99 Pleroma #8037 dependency screen, 2026-11-25

Screened Pleroma #8037 from the fixed commit inventory and local dependency state before fetching its patch. Its two branch commits update jose and Bandit; local jose is already 1.11.13, and Bandit is not selected by mix.exs or mix.lock. Merge commit 95e210646b553076d4168b075588bbbb684c3755 adds no unique behavior. No patch was fetched, no code changed, and no deployment was needed. This contributes three screened SHA dispositions, zero fresh patch reviews, and zero implementations.

The current matrix is 2,023 total / 462 reviewed / 58 implemented / 1,561 remaining; Pleroma is 217 / 113 / 37 / 104. The full project table is in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r99-pleroma-8037-dependency-screen-2026-11-25).




## R100 Pleroma #8039 shallow changelog fetch, 2026-11-25

Reviewed Pleroma #8039 once. The exact upstream patch avoids fetching full target-branch history, tags, and blobs for the changelog check. Canonical tools/check-changelog had the same expensive fetch, so it now uses a shallow, no-tag, blob-filtered fetch of the target tree while retaining the local GitLab target-branch variable and the current changelog diff check. An empty skip fragment was added for the CI changelog rule. Branch SHA f26a760f86b9353ab27c1c1f692e246d47c1603d; merge SHA a17da1a43156efe8cf904f1a612149633f095f6a. This is a CI-only change. No runtime deployment or tests were run.

## R101 Pleroma #8038 GIN search limit scope, 2026-11-25

Reviewed Pleroma #8038 once. Its global GIN limit could truncate unrelated index scans. Canonical code has no global setting and already sets gin_fuzzy_search_limit to 0 only inside the transaction-local search query in lib/pleroma/search/database_search.ex. The issue is already avoided, so no source change or deployment applies. Branch SHA fa8541309c7fa0e45dd63ee71d054f8ab1da0369; merge SHA a9bea940a40a3ad778c06ea352c9d243e3177978.

R100 and R101 add four SHA dispositions, two fresh patch reviews, and one implementation. Matrix totals are 2,023 / 466 / 59 / 1,557; Pleroma is 217 / 117 / 38 / 100. The full project table follows.




## R102 Pleroma #8035 quote entity screen, 2026-11-25

Screened Pleroma #8035 by commit subject and local API coverage. The BE already emits a visibility-checked nested quote entity in StatusView and declares that field in the status schema. The branch SHA is 3890fbc1277df31f51f705daebdb706d71f4184b; merge SHA is a019cb7466b3aa722bdcd32edb05cc616480a0c2. No patch was fetched or code changed. This adds two screened SHA dispositions, with no fresh patch review or implementation.

The matrix is 2,023 total / 468 reviewed / 59 implemented / 1,555 remaining; Pleroma is 217 / 119 / 38 / 98. The full project table is in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r102-pleroma-8035-quote-entity-screen-2026-11-25).

## R103 Pleroma #8027 protocol-relative media proxy URLs, 2026-11-25

Freshly reviewed Pleroma #8027 once. The feature SHA is `5cd6894a66aa8e7f8a7406cfc840aa4ee8403205`; changelog SHA is `0006a478bb031831961a2b488d809e8ff01b128c`; merge SHA is `24738790c3b61ef90c7447437520913db958c4d2`. No prior PR or exact-SHA receipt existed. Network-path URLs now normalize to HTTPS in the existing media proxy URL and preview routes and inline image scrubber, retaining current URL safety checks. Only BE runtime code changed; no FE source change or test run applies.

R103 was deployed B then A. Both warnings-as-errors production compiles, runtime checks, full source-manifest comparisons, direct/public endpoints, frontend JS parity, and a two-minute readiness soak passed. No migration ran. Rollback archives are retained and verified. Exact paths, hashes, node timestamps, and the complete project matrix are in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md).

This adds three reviewed SHA dispositions, one fresh patch review, and one implementation. Current matrix: 2,023 total / 471 reviewed / 60 implemented / 1,552 remaining; Pleroma is 217 / 122 / 39 / 95 and Mastodon is 459 / 102 / 2 / 357. Since R97, Pleroma has contributed the most useful adaptations by volume (39), followed by Fedify (9); Mastodon has contributed 2 from 102 reviewed SHAs.

## R104 Pleroma SHA receipt reconciliation, 2026-11-25

Six previously unmatched inventory SHAs map to existing PR reviews: #7994 merge `84aca82639f2e37d08cf3386e1d4ee4f0ed2263d`; #8067 merge `1093a8291e8fdfe54a6390e8dbab94d552f49b90`; #8069 feature commits `0671ab2a798028c14d8ef30ce73c7dd6f3f31077` and `715c130d5dfd2e2df81f31bb3e4fbd9af9c3edb8`; #8071 feature commit `99cc947228e4762ba983c5e9951bd72fe6c0a235`; and #8072 merge `f0c99c0babcde3be2e856556faea0386fb77078e`. Exact PR receipts were checked before any patch fetch. No patch was fetched or reread, and no new implementation is counted.

This adds six SHA dispositions, no fresh patch review and no implementation. Current matrix is 2,023 total / 477 reviewed / 60 implemented / 1,546 remaining; Pleroma is 217 / 128 / 39 / 89. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for all project totals.

## R105 Pleroma #8020 literal filter phrases, 2026-11-25

Freshly reviewed Pleroma #8020 once from the official patch. Branch commits `f975db87191fae2d1e40d8736d49434352a71344` and `422a1d1475bd3db41a05b1a36036f8ae0c27b3c9`, plus merge `f4e8834e65d6d058c4a7d9571e322637241808b8`, add literal phrase escaping and `whole_word: false` matching. Canonical `Pleroma.Filter` already has equivalent regex escaping and whole-word boundaries, with explicit Unicode word-character handling. No BE/FE code change or deployment applies. Upstream adds PostgreSQL regex regression coverage; local tests cover in-memory matching but do not directly exercise that database regex string. No tests were added or run.

R105 adds three reviewed SHA dispositions, one fresh patch review, and zero implementations. Current matrix: 2,023 total / 480 reviewed / 60 implemented / 1,543 remaining; Pleroma is 217 / 131 / 39 / 86. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for per-project counts.

## R106 receipt guard correction, 2026-11-25

- Pleroma #8023 was already screened: the earlier audit records that notification filtering handles missing content and links to `/pulls/8023`. The R106 guard checked `#8023` and full SHAs but missed that URL form, so I fetched the official patch and repeated the review. No new disposition is counted.
- The patch SHA256 was D21CAFF4857BAB4B35E6EA79E9782B1F7F30C3317C65139973A5C3D5C79C98E5. Canonical `lib/pleroma/notification.ex` already checks that content is binary before `Regex.match?`; the existing notification test covers related objects without content while filters exist. No source, changelog, or FE change was made, and no deployment occurred. The notification source SHA matches the R103 candidate manifest.
- Matrix unchanged: 2,023 total / 480 reviewed / 60 implemented / 1,543 remaining. Pleroma: 217 / 131 / 39 / 86.
- Before fetching any further patch, search for `#<id>`, `/pulls/<id>`, `/pull/<id>`, `/merge_requests/<id>`, full feature and merge SHAs, and SHA prefixes in all audit records.

## R107 Pleroma #8026 zero-dimension attachments, 2026-11-25

Reviewed the official [Pleroma #8026 patch](https://git.pleroma.social/pleroma/pleroma/pulls/8026) once (SHA-256 `B3930F376D2D5F7876576113A8F7F68B174B608A94264D17C21732A0F4134327`). Feature commits are `9443aba06ceed356fbafe869a5abb8a4ba0af510` and `283035ad4f9da126dae4205645662f3c83e6678a`; merge commit is `d54ff52691d7bbbd1d9923ae163d873119b9b37d`.

The patch prevents aspect-ratio calculation when either attachment dimension is zero. Canonical `StatusView` already required positive height and preserved the width/height metadata fallback; it now also requires positive width. Added `changelog.d/attachment-zero-width.fix`. This is a backend-only behavior, so no FE source change applies. No tests were added or run.

The first R107 stage archive omitted `release-pins.sha256` and stopped on PVE1 before staging either app container. It did not drain, stop, compile, or edit either service. R108 used a separate staging path with the missing pin file included.

## R108 Pleroma #8026 HA deployment, 2026-11-25

Deployed social-b at `2026-11-25T15:18:15Z`, then social-a at `2026-11-25T15:21:51Z`. Both warnings-as-errors production compiles and runtime checks passed. The 1,858-path candidate manifest is `c36818478e8b4bec5e0ab0ed27ea3456fa460cbad548f80fbc09eb879d4e9fe7`; both live manifests match it. Overlay SHA-256 is `52c3fec822d02a45aadb1767327a6659476ca0c57e049bd646bc823839326810`. Both scoped rollback archives verify with SHA-256 `6388e77305408909d43cbd2cc80c8a82970eab56946ef68faa76330aca9812e6`.

Both nodes are active and ready with two connected peers and replicated media. PostgreSQL remains writable on social-a with social-b streaming and an active replication slot. Direct and public instance/health reads, the known profile and status HTML ActivityPub links, and served frontend assets on both nodes passed. The frontend assets match across the pair. No migration or user-visible write occurred. The complete per-project counts are in the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md).

R107 adds three reviewed SHA dispositions, one fresh patch review, and one implementation. The matrix is 2,023 total / 483 reviewed / 61 implemented / 1,540 remaining; Pleroma is 217 / 134 / 40 / 83.

## R109 Pleroma #8025 early source screen, 2026-11-25

Screened the official [Pleroma #8025](https://git.pleroma.social/pleroma/pleroma/pulls/8025) commit metadata after the PR URL, full-SHA, and prefix receipt search found no earlier review. Feature commits are `555d93bc33aaca81212850d688952b29c5241f78` and `f5898ab0fb25cf1f7282fc7849303e0ec9696174`; merge commit is `7ccdd471349854794c3158b59ebe644dfbc13eff`. No patch was fetched.

The local `Pleroma.User.Query` explicitly supports `is_active`, applies it using the correctly bound `[u]` qualifier, and implements `deactivated: false` with the same `u.is_active == true` predicate. The familiar-follower query already applies the supported active-user filter. The upstream subjects therefore describe behavior already present locally; no BE or FE change, test, or deployment applies.

R109 adds three screened SHA dispositions and no fresh patch review or implementation. The matrix is 2,023 total / 486 reviewed / 61 implemented / 1,537 remaining; Pleroma is 217 / 137 / 40 / 80.

## R110 Pleroma #8012 profile scope, 2026-11-25

Freshly reviewed official [Pleroma #8012](https://git.pleroma.social/pleroma/pleroma/pulls/8012) once. Feature SHA `530ae4b339f006f500ad2b736a1016c4b444f510`; merge SHA `6963c22fcf4c39329fe751b24ec90e9abd62264b`. The fetched official patch SHA-256 is `607cc23f8850f2801836c17f1966dd91eb6c3eb20c648131e2124113259ee35d`. Expanded PR URL, full-SHA, and prefix searches found no prior receipt.

The patch adds a Mastodon-compatible `profile` OAuth scope that permits `GET /api/v1/accounts/verify_credentials`. Canonical account rendering already gates owner-only fields on the same-user `for` option. The controller now allows `profile` or `read:accounts` on this endpoint, returning the public account representation to profile-only tokens while retaining the existing full owner view for `read:accounts`. Other account endpoints still require `read:accounts`.

Backend changes: `account_controller.ex`, `account_operation.ex`, the English OAuth scope catalog and template, plus `changelog.d/oauth-profile-scope.add`. No frontend source change applies. No tests were added or run. Both nodes passed warnings-as-errors production compilation and the runtime check. The profile-only token path was not exercised against production; production validation used existing read-only endpoints.

R110 deployed social-b at `2026-11-25T16:30:18Z`, then social-a at `2026-11-25T16:33:15Z`. The 1,858-path candidate source manifest is `0eb3afa82f1cdad8f3403fdc63eaabbc17d3927843802b991d89104ff3423d3f`; the overlay SHA-256 is `20e683e0cb69c83b1ac77c35de014880ff99e977ae08650214667bac846d9986`. Both retained rollback archives verify: social-a `4a4617e1becc83a0e44fc2ea3ff383edf5fca3e66ee308433e4ad4ed6df08aef`, social-b `9b7eabc6cdc5dbfb763d5e9fc4b132ae76e26c64e493156c6f39178331472777`.

Final verification passed for cluster quorum and placement, complete source parity on both nodes, readiness and two connected peers, public instance/health reads, direct account reads, profile/status ActivityPub HTML links, and three frontend assets per node with cross-node equality. PostgreSQL writer, streaming replica, active replication slot, and replay lag below 5 ms were confirmed. Journals were clean, no migration or user-visible write occurred, and R110 temporary staging copies were removed while rollback archives were retained.

R110 adds two reviewed SHA dispositions, one fresh patch review, and one implementation. The matrix is 2,023 total / 488 reviewed / 62 implemented / 1,535 remaining; Pleroma is 217 / 139 / 41 / 78. Discourse non-ActivityPub remains out of scope. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for the per-project table.

## R111 Pleroma #8016 and #8017 security release sync, 2026-11-25

Screened the official [Pleroma #8016](https://git.pleroma.social/pleroma/pleroma/pulls/8016) and [#8017](https://git.pleroma.social/pleroma/pleroma/pulls/8017) pages after the expanded PR URL and SHA receipt search found no prior disposition for these releases. No patch was fetched. #8016 updates Bandit and Hackney for the 2.11.1 security release, drops Hackney's partial body from truncated-read errors, updates comments, and prepares the release. #8017 describes the merge back into `develop` as clean.

The local backend already vendors Hackney 4.12.1 from its published source archive, uses Certifi 2.19.0, and maps `{:error, {:closed, partial}}` to `{:error, :closed}` in `Pleroma.HTTP`. Bandit is not selected: the application declares `plug_cowboy` and has no locked Bandit package. Thus the security dependency levels and truncated-read behavior are already covered, while the release preparation and comments have no runtime behavior to adapt. No BE or FE source change, test, or deployment applies.

Newly dispositioned SHAs: `90479b3415b6692cc5c903a606610a5371bf11fb` (Bandit version), `eabdde8a2086759c7f39976e3780974dc5196a9d` (Hackney version), `26486b041b577a5694684f3975736c839ee4ae5a` (comments), `006ad1c7d07c8b3036ebb3a026a955cd4136d267` (release preparation), `762058f2c5c0fa28aec13132bccd1ce454b9ff7a` (merge into stable), `15361ea91774a9c508535346b3aaea6143c758d0` (stable sync into develop), and `70f9b8542fbb40792b7426aebdeae60054b9f194` (PR merge into develop). The eighth associated SHA, `48ec8518a31f61203d7e8726a4da0a7244fa5695`, was already counted and adapted in the earlier audit; it was not reread or recounted here.

R111 adds seven reviewed SHA dispositions from two source screens, zero fresh patch reviews, and zero implementations. The matrix is 2,023 total / 495 reviewed / 62 implemented / 1,528 remaining; Pleroma is 217 / 146 / 41 / 71. Discourse non-ActivityPub remains out of scope. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for project totals.

## R112 Pleroma #8024 rate-limiter test stability, 2026-11-25

The expanded receipt search confirmed that Pleroma #8013, #8014, #8015, #8019, and #8022 already have dispositions in the earlier audit and continuity records. No patch was reopened and none of those commits was recounted. Pleroma #8023 was already resolved as a duplicate screen in R106.

Reviewed the official [Pleroma #8024 patch](https://git.pleroma.social/pleroma/pleroma/pulls/8024) once. Feature SHA `985ad29724636ae66ec217f4075aa992b0925e06`; merge SHA `d15e62fa0a527979e3033f6fac4e856d6fe1d6cd`. It lengthens two short limiter windows used by tests that assert bucket counts but expire the bucket explicitly or do not test expiration. The canonical `rate_limiter_test.exs` has the same 80 ms and 50 ms windows in corresponding cases. Both are now 60 seconds with comments explaining that this keeps slow CI from rotating the buckets mid-assertion. Added the empty `changelog.d/rate-limiter-test-flake.skip` fragment. This is a test-only BE change; no FE or runtime source changed, no tests were run, and no deployment applies.

R112 adds two reviewed SHA dispositions, one fresh patch review, and one test-only implementation. The matrix is 2,023 total / 497 reviewed / 63 implemented / 1,526 remaining; Pleroma is 217 / 148 / 42 / 69. Discourse non-ActivityPub remains excluded. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for per-project totals.

## R114 Mastodon #41794 featured-tag partial removal, 2026-11-25

Screened Mastodon commit `9bd703117f9945f9a3ac657ba045e2549898bfcc` / [PR #41794](https://github.com/mastodon/mastodon/pull/41794) after the expanded receipt search found no prior disposition. The commit deletes a 17-line Rails/Haml partial at `app/views/settings/featured_tags/_featured_tag.html.haml`. The canonical FE has no featured-tag settings editor; its only `featured_tags` reference is the instance schema's `max_featured_tags` field. This is removal of a Mastodon-specific unused view, with no local behavior to adapt. No patch was fetched, no code or tests changed, and no deployment applies.

R114 adds one screened SHA disposition, no fresh patch review, and zero implementations. The matrix is 2,023 total / 498 reviewed / 63 implemented / 1,525 remaining; Mastodon is 459 / 103 / 2 / 356. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for per-project totals.

## R115 Mastodon 18-commit delta and frontend rollout, 2026-11-25

Compared Mastodon from the previous checked head 2c32e501... through d396a98c329ad651beb9e8bd475649ab518e7b30. All 18 intervening commits are newly dispositioned; no prior commit receipt matched. Pleroma had no new commits. The exact Mastodon SHAs, upstream dates, reasons and outcomes are in [the R115 ledger](UPSTREAM_MASTODON_DELTA_2026-11-25.tsv). R115 adds 18 reviewed dispositions: one frontend adaptation, one dependency update deferred by the local one-week npm minimum-age gate, and 16 with no local change. The deferred eslint-plugin-jsdoc 65.5.2 update becomes age-eligible after the gate expires.

The useful adaptation is Mastodon Crowdin commit 18a36b09e39529e683a3fe9352c906fd147d27d0: src/locales/it.json now renders status.unmute_conversation as “Riattiva la conversazione”. video.unmute already had clearer local wording and remains unchanged. The FE changelog records the visible translation improvement. No backend behavior changed, so no BE runtime rollout, migration or restart was needed.

The canonical FE was built once with Node 26.12.1 and Yarn 4.18.1. yarn install --immutable and yarn build completed; Yarn reported existing ESLint peer-range warnings. No tests were run. The immutable release contains 1,981 manifest paths. Archive SHA-256: 324749236edb009487becdd22a756b0f8c45edb5e3b605a75d4ba37906cd6f74. Manifest SHA-256: 4cf38c9d02157d4ecba1e454badce407306a9316227931b25caea5d046325390. Entry packs/index-BQmFdm4Y.js SHA-256: 26670832116b33741ea378fb868bed9024466f816b010130621165dad7ea3e32; service worker SHA-256: 13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44; Italian chunk SHA-256: 12ec6a3a8938c32e1973f4d8ca16d684e51eb3fbd6d86e19e1d3b4968be16b81.

Rolled out social-b first, then social-a. The entry index activated on B at 2026-11-25T18:12:46Z and on A at 2026-11-25T18:17:48Z. For each node the prepared delta was 803 added, 264 replaced and 914 unchanged files. Scoped rollback archives contain the 264 replaced files and verify: B 551f10d544d16aea650e8d0c1fb42f0b94d705357e6f745e722843eee4e2c4e5, A 94cb9893c0a8ba605782353217df35914c04e9485682988a4a3530a678f6006f. The rollback directories remain under /var/backups/unfathomably/uf-upstream-20261125-mastodon-r115-social-b-fe and /var/backups/unfathomably/uf-upstream-20261125-mastodon-r115-social-a-fe.

Both nodes are undrained and report ready with two connected peers. Direct checks on each and public checks passed for /, /settings/profile, /manifest.json, /sw.js, the entry and runtime bundles, the Italian locale chunk and /api/v1/instance; all returned HTTP 200 with expected content types, and the Italian chunk includes the new text. Public health identified both nodes. The targeted 30-minute Pleroma journal scan on each node found no 500 responses, static-file misses or controller errors. Temporary staging directories were removed after recording the release; rollback archives were retained.

R115 adds 18 reviewed commits and one implementation. Current matrix: 2,041 total / 516 reviewed / 64 implemented / 1,525 remaining. Mastodon is 477 / 121 / 3 / 356; Pleroma remains 217 / 148 / 42 / 69. The three Discourse ActivityPub commits remain 3 / 3 / 1 / 0 and were not reopened; non-ActivityPub Discourse remains excluded. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md).

## R116 Mastodon two-commit delta, 2026-11-25

Official Mastodon main advanced from d396a98c329ad651beb9e8bd475649ab518e7b30 to 6c29cb4b9c1f8b3f9a1be23f0efb9c5ac64155a3. The compare contained two commits. Official Pleroma develop remained at 8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6.

Reviewed [ff066e9b6f35aba9a2f5577a529e1e571676c060](https://github.com/mastodon/mastodon/commit/ff066e9b6f35aba9a2f5577a529e1e571676c060), the revert of Mastodon's extra composer-history-entry fix. Canonical FE ModalRoot already stores a keyed history buffer and calls history.goBack() only while the active soapboxModalKey still matches. No adaptation applies.

Reviewed [6c29cb4b9c1f8b3f9a1be23f0efb9c5ac64155a3](https://github.com/mastodon/mastodon/commit/6c29cb4b9c1f8b3f9a1be23f0efb9c5ac64155a3), which removes a secondary-text color override from Mastodon's emoji text field module. The local FE has no matching emoji text field module or equivalent selector; its emoji buttons use utility classes. No adaptation applies. Both full commit records, local reasons and official patch SHA-256 values are in the [R115/R116 commit ledger](UPSTREAM_MASTODON_DELTA_2026-11-25.tsv).

R116 adds two reviewed commits and zero implementations. No source, changelog or deployment change was needed, so no tests or build were run. Current matrix: 2,043 total / 518 reviewed / 64 implemented / 1,525 remaining. Mastodon is 479 / 123 / 3 / 356; Pleroma remains 217 / 148 / 42 / 69. The three Discourse ActivityPub commits remain closed at 3 / 3 / 1 / 0; non-ActivityPub Discourse remains excluded.

## R117 Mastodon #41789 Renovate grouping, 2026-11-25

Reviewed [Mastodon commit b9b2b42a1a31541ded146320f0f8de92ff290282](https://github.com/mastodon/mastodon/commit/b9b2b42a1a31541ded146320f0f8de92ff290282), PR #41789, after searches for the full SHA, PR number and pull URL found no earlier disposition. The patch adds a Renovate group for patch and minor updates to `vitest` and `@vitest/*`, excluding those packages from the generic group.

The canonical FE has a minimal `renovate.json` with no package grouping rules. Its package manifest has one direct Vitest dependency and no direct `@vitest/*` dependencies, so the upstream grouping would not combine any current updates. No BE or FE source change, test, build or deployment applies.

R117 adds one reviewed commit and zero implementations. Current matrix totals are 2,043 / 519 reviewed / 64 implemented / 1,524 remaining; Mastodon is 479 / 124 / 3 / 355. The three Discourse ActivityPub commits were not reopened. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for the per-project table.

## R118 Mastodon #41792 server-check page title, 2026-11-25

Reviewed [Mastodon commit 5e5903e60bd770dcd45b0fb3a7a7b945a180cdf3](https://github.com/mastodon/mastodon/commit/5e5903e60bd770dcd45b0fb3a7a7b945a180cdf3), PR #41792, after the full-SHA and PR-receipt search found no prior disposition. The patch sets the HTML page title for Mastodon's Rails server-check page; that page already has a visible heading.

The canonical FE has no matching server-check route. Its nearest admin health view supplies a label to the shared `Column`, which already sets the browser title through `Helmet`. No title behavior is missing in the corresponding local UI, so no BE or FE change, test, build or deployment applies.

R118 adds one reviewed commit and zero implementations. Current matrix totals are 2,043 / 520 reviewed / 64 implemented / 1,523 remaining; Mastodon is 479 / 125 / 3 / 354. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for the per-project table.

## R119 Mastodon #41154 unused Rails test-file configuration, 2026-11-25

Reviewed [Mastodon commit bd1bcce9da973269199c71735b6bb45df5ef4a15](https://github.com/mastodon/mastodon/commit/bd1bcce9da973269199c71735b6bb45df5ef4a15), PR #41154, after the expanded SHA and PR receipt search found no earlier disposition. The patch removes a Paperclip test upload path and RSpec suite cleanup for Rails' `spec/test_files` directory.

The canonical BE and FE contain no Paperclip or Rails test setup. The only local `test_files` reference is a fixture list in an ExUnit uploaded-media test and is unrelated to the removed Rails configuration. No source change, test, build or deployment applies.

R119 adds one reviewed commit and zero implementations. Current matrix totals are 2,043 / 521 reviewed / 64 implemented / 1,522 remaining; Mastodon is 479 / 126 / 3 / 353. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for the per-project table.

## R120 Mastodon #41660 IME composition guard, 2026-11-25

Reviewed [Mastodon commit db73b26491bcccf679967dd9bde1aeaa7b9e8b7a](https://github.com/mastodon/mastodon/commit/db73b26491bcccf679967dd9bde1aeaa7b9e8b7a), PR #41660. Upstream returns from the poll Enter handler while an input method editor is composing text, preserving partially composed answers.

The canonical FE routes poll options through shared AutosuggestInput. It already ignored legacy composition key code 229 but did not check nativeEvent.isComposing. Added that composition-state check to the shared guard and recorded the visible fix in the FE changelog. This protects poll answers and other autosuggest inputs. No BE source change.

The canonical FE was built once with Node 26.12.1 and Yarn 4.18.1. yarn install --immutable and yarn build passed with the existing ESLint peer-range warning. No tests were run. The immutable release contains 1,981 paths. Archive SHA-256: 606ef5e2ffe0e0a65ea736a1cfb2855e70a1c009f68dea35d38d8c6cb02b7315. Manifest SHA-256: 2e0856a27a75de45a1303b74b3cada1a2af05265394b6f1f7bbeae457bee7c2e. Entry index SHA-256: 982ddf7a0d9c510148260b241cf581e34ee060ca2a02f22adaa9ed0e0c218b56; service worker SHA-256: 13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44; entry bundle SHA-256: 09a74b8b025878f3b6a48a69985e447c49d88fd3ddc17f9933841614b2a68835; IME bundle SHA-256: 1416e8d0b37905b2338dfcfd3ad5b7f6255f384508d6b6666773a5494f05c802; Italian chunk SHA-256: 12ec6a3a8938c32e1973f4d8ca16d684e51eb3fbd6d86e19e1d3b4968be16b81.

Deployed the same artifact to social-b and then social-a. Each node prepared 801 added, 84 replaced and 1,096 unchanged manifest paths. Apply receipts were recorded at 2026-11-25 19:37:14 UTC on B and 19:44:16 UTC on A. Scoped rollback archive SHA-256 values: B 9b26bb23b8ed76c4abac0e397b7daa2acae964728704d0c7f9a09c80665b50de; A 71da9c45af3aadd8f012ab807e4601c4746d2edae41d4f178efad16dc42651c9. Both archives remain under /var/backups/unfathomably/uf-upstream-20261125-mastodon-r120-ime-social-b-fe and /var/backups/unfathomably/uf-upstream-20261125-mastodon-r120-ime-social-a-fe and pass checksum verification.

Both nodes are undrained, ready and connected to two peers. Direct root and deep-route checks, service-worker and bundle hashes, content types and /api/v1/instance succeeded on each node. The public root and R120 assets returned HTTP 200 with the root referencing the new entry bundle. Temporary stage and upload directories were removed. The targeted journal scan found no 404/500 responses or controller errors; static.css requests returned 200. The two readiness 503s on A occurred during its planned drain. A broader B scan also showed unrelated remote media proxy connection errors to social.musing.studio.

R120 adds one reviewed Mastodon commit and one implementation. Current matrix totals are 2,043 / 522 reviewed / 65 implemented / 1,521 remaining; Mastodon is 479 / 127 / 4 / 352. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for all project counts.
## R121 Mastodon #41203 redundant automated-account guard, 2026-11-25

Reviewed [Mastodon commit 99c631716aa6ab37712014061d11e9fceb011ee6](https://github.com/mastodon/mastodon/commit/99c631716aa6ab37712014061d11e9fceb011ee6), PR #41203, after the full-SHA, PR and URL receipt search found only the inventory row. Mastodon’s prune query already applies the non_automated scope, which excludes Application and Service actor types; bot? checks those same types. Removing the per-row bot check is therefore a no-op.

The canonical BE has no accounts-prune CLI. Its stale remote actor cleanup uses a separate dependency and retention policy that preserves service actors when remote Create activities still reference them. The upstream simplification has no redundant local guard to remove. No source change, test, build or deployment applies.

R121 adds one reviewed Mastodon commit and zero implementations. Current matrix totals are 2,043 / 523 reviewed / 65 implemented / 1,520 remaining; Mastodon is 479 / 128 / 4 / 351. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for all project counts.
## R122 Mastodon #41683 i18n task matcher, 2026-11-25

Reviewed [Mastodon commit a2f7cc43b0f2f226985aaf248b89cb1b37072f3b](https://github.com/mastodon/mastodon/commit/a2f7cc43b0f2f226985aaf248b89cb1b37072f3b), PR #41683, after full-SHA, PR and URL receipt searches found only the inventory row. It enables the Ruby default i18n subject AST matcher and narrows ignore rules for dynamic mailer-subject keys.

The canonical BE uses Gettext and has no i18n-tasks configuration or equivalent Ruby mailer-subject keys. The canonical FE uses FormatJS extraction and a project-specific locale checker. The upstream AST matcher and ignored key patterns do not map to either project. No source change, test, build or deployment applies.

R122 adds one reviewed Mastodon commit and zero implementations. Current matrix totals are 2,043 / 524 reviewed / 65 implemented / 1,519 remaining; Mastodon is 479 / 129 / 4 / 350. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for all project counts.
## R123 Mastodon #41749 unused CSS selectors, 2026-11-25

Reviewed [Mastodon commit edf6e6d19ad3658bdb8c28b3fcdb92a2302cbdff](https://github.com/mastodon/mastodon/commit/edf6e6d19ad3658bdb8c28b3fcdb92a2302cbdff), PR #41749, after full-SHA, PR and URL receipt searches found only the inventory row. It deletes unused admin, component and form selectors from Mastodon Sass.

The canonical FE has no matching selectors or markup for the removed report, batch-form, sign-in, quick-nav, prompt or pagination classes. Its styling uses its own component and utility classes, so there is no safe local selector cleanup to derive from this patch. No source change, test, build or deployment applies.

R123 adds one reviewed Mastodon commit and zero implementations. Current matrix totals are 2,043 / 525 reviewed / 65 implemented / 1,518 remaining; Mastodon is 479 / 130 / 4 / 349. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md) for all project counts.
## R124 Mastodon #41662 Rolldown Linux build compatibility, 2026-11-25

Reviewed [Mastodon commit e354b251b5901f5576fb8b5da3625bfa52d67451](https://github.com/mastodon/mastodon/commit/e354b251b5901f5576fb8b5da3625bfa52d67451), PR #41662. Canonical FE already declares Vite ^8.3.8, so that part required no change. The useful part is the upstream Rolldown resolution from 1.2.18 to 1.2.19, which adds the optional wasm32-WASI binding and its runtime metadata. The Rolldown 1.2.19 release fixes Linux x64 GNU startup on older CPUs, which applies to this project's Linux GitLab CI build.

Updated only the existing Rolldown lock resolution in canonical FE and recorded it in the FE changelog. The production build passed with Node 26.12.1 and Vite 8.3.8. A SHA-256 comparison of the 1,987-file candidate build with the existing dist found identical names and bytes for all 1,324 non-source-map files; 663 source maps differed. No runtime asset changed, so no frontend artifact was rolled out to social-a or social-b.

R124 adds one reviewed Mastodon commit and one implementation. Current matrix: 2,043 total / 526 reviewed / 66 implemented / 1,517 remaining; Mastodon is 479 / 131 / 5 / 348. Pleroma remains the largest source by adaptation count at 42 / 148. Discourse ActivityPub has the highest proportion at 1 / 3 on a small, closed cohort; non-ActivityPub Discourse remains excluded. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r124-mastodon-41662-rolldown-linux-build-compatibility-2026-11-25) for the full table and disposition.
## R125 Mastodon #41761 invalid JSON on redirect pages, 2026-11-25

Reviewed [Mastodon commit 12e9c0df0c79f1035bbbfffdc92abef0c2577252](https://github.com/mastodon/mastodon/commit/12e9c0df0c79f1035bbbfffdc92abef0c2577252), PR #41761. It limits Mastodon's account, status and collection redirect routes to HTML. Canonical BE has no matching /redirect route family. Its profile/feed endpoints explicitly handle ActivityPub JSON, and unimplemented API paths return JSON 404s; the broad frontend fallback serves the static app for unrelated web paths. There is no safe equivalent route constraint to port.

## R126 Mastodon #41767 regional locale names, 2026-11-25

Reviewed [Mastodon commit 8f5b46c5bbcdb899dfc1ee85978230e661d91354](https://github.com/mastodon/mastodon/commit/8f5b46c5bbcdb899dfc1ee85978230e661d91354), PR #41767. Canonical BE has no equivalent locale-name helper. The FE translation components already use Intl.DisplayNames for regional language tags and fall back to the original tag if the browser cannot resolve it. The BE's three-letter book language names serve a separate catalog and are not UI locales. No local change applies.

## R127 Mastodon #41783 ESLint dependency refresh, 2026-11-25

Reviewed [Mastodon commit 5ff75a09130eaad1a066715e37426af4004307cf](https://github.com/mastodon/mastodon/commit/5ff75a09130eaad1a066715e37426af4004307cf), PR #41783. Canonical FE already uses ESLint 10.14.0 and eslint-plugin-formatjs 8.1.4; it does not have Mastodon's Storybook lint plugin or a streaming workspace. Its JSDoc plugin was 65.4.5 and its TypeScript ESLint parser/plugin pair was 8.72.1. Updated those tools to 65.4.10 and 8.73.0 using the FE's existing semver-range style. Yarn immutable install completed with the existing ESLint peer-range warning from eslint-plugin-import and other dependencies. These are lint-only dependencies; no app asset or HA rollout changed.

## R128 Mastodon #41777 Playwright update, 2026-11-25

Reviewed [Mastodon commit a3093ac18902ceefeddd3c266ae9d0b729f2f34f](https://github.com/mastodon/mastodon/commit/a3093ac18902ceefeddd3c266ae9d0b729f2f34f), PR #41777. It updates Mastodon's Ruby Playwright client and JavaScript Playwright package. Canonical BE is Elixir and FE has no Playwright dependency in its manifest. No local package or test harness is affected.

## R129 Mastodon #41409 moderation action page, 2026-11-25

Reviewed [Mastodon commit 59e42a488c7adac8fc97e501c8882596e57b2e23](https://github.com/mastodon/mastodon/commit/59e42a488c7adac8fc97e501c8882596e57b2e23), PR #41409. It redesigns Mastodon's Rails account-action form around its warning presets, suspend/silence actions, email notices and included statuses. Our FE moderator modal offers separate reversible deactivation and irreversible deletion with explicit confirmation text. The BE action model has no matching warning-preset/email-notification flow, so the page logic does not transfer safely.

## R130 Mastodon #41426 FormatJS unplugin update, 2026-11-25

Reviewed [Mastodon commit 4a082a2fd619011f7fa66cb15a549ea2fe0ad876](https://github.com/mastodon/mastodon/commit/4a082a2fd619011f7fa66cb15a549ea2fe0ad876), PR #41426. Canonical FE does not depend on @formatjs/unplugin; it extracts and compiles messages with the FormatJS CLI and uses eslint-plugin-formatjs. There is no matching bundler plugin resolution to update.

R130 closes six new Mastodon reviews, with one useful implementation. Current matrix: 2,043 total / 532 reviewed / 67 implemented / 1,511 remaining; Mastodon is 479 / 137 / 5 / 342. Pleroma leads by adaptation count at 42. Discourse ActivityPub has the highest observed proportion at 1 / 3 (33.3%) on a small cohort; Fedify is 9 / 31 (29.0%) across a larger sample. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r130-mastodon-41426-formatjs-unplugin-update-2026-11-25) for all project counts.
## R131 Mastodon #41785 navigation design fixes, 2026-11-25

Reviewed [Mastodon commit 4952cacc30544ffc09a61f553b65fa36d1ba8bc2](https://github.com/mastodon/mastodon/commit/4952cacc30544ffc09a61f553b65fa36d1ba8bc2), PR #41785. It adjusts Mastodon's navigation-panel lockup, menu truncation, collapsed menu width, signed-out controls and layout spacing. Canonical FE uses a mobile sidebar drawer and a separate profile header with different components and Tailwind layout; the source selectors and panel behavior do not map cleanly. No local change applies.

## R132 Mastodon #41784 Storybook dependency refresh, 2026-11-25

Reviewed [Mastodon commit 234e91f4f44faa6865c3472db14ff011625404b3](https://github.com/mastodon/mastodon/commit/234e91f4f44faa6865c3472db14ff011625404b3), PR #41784. Canonical FE has no Storybook, Chromatic or Storybook addon dependency. No package update applies.

## R133 Mastodon #41782 advanced navigation state, 2026-11-25

Reviewed [Mastodon commit 6799be894527746d91113503fe1a8cdf2a2efc19](https://github.com/mastodon/mastodon/commit/6799be894527746d91113503fe1a8cdf2a2efc19), PR #41782. It stores separate collapsed-state keys for single-column and multi-column navigation. Our FE sidebar is a mobile drawer with only open/close state; it has no persisted collapsed sidebar or advanced multi-column mode. No equivalent state bug exists to fix.

## R134 Mastodon #41781 profile action button sizing, 2026-11-25

Reviewed [Mastodon commit bed6dd747b1ea219f9aba1350b0cc258ba2516f0](https://github.com/mastodon/mastodon/commit/bed6dd747b1ea219f9aba1350b0cc258ba2516f0), PR #41781. Mastodon sizes its account-header actions from its own responsive breakpoint hook and also changes its mobile navigation height. Our profile header uses a different mix of action, subscription and icon controls and has no corresponding shared breakpoint hook. The sizing values do not port safely without a separate responsive UI change.

## R135 Mastodon #41780 add to custom feed after follow request, 2026-11-25

Reviewed [Mastodon commit 93bb496b4bab63c4b0f506681ec5a439546e63a3](https://github.com/mastodon/mastodon/commit/93bb496b4bab63c4b0f506681ec5a439546e63a3), PR #41780. The local account menu already offers list membership for followed accounts and, when the Pleroma API family is active, for non-followed accounts as well. That Pleroma path includes pending follow requests, so the local behavior already covers the case. No source change is needed.

## R136 Mastodon #41779 multi-column scrollbar gutter, 2026-11-25

Reviewed [Mastodon commit 4a27f9306eb5d7a869244cedb1856e61e93f70d0](https://github.com/mastodon/mastodon/commit/4a27f9306eb5d7a869244cedb1856e61e93f70d0), PR #41779. Canonical FE has no Mastodon multi-column layout classes or corresponding global scrollbar gutter rule; its timelines use separate scrolling components. No CSS selector or layout behavior to change.

R136 adds six reviewed Mastodon commits and no implementation. Current matrix: 2,043 total / 538 reviewed / 67 implemented / 1,505 remaining; Mastodon is 479 / 143 / 5 / 336. Pleroma remains the largest source by adaptation count at 42. Discourse ActivityPub has the highest observed proportion at 1 / 3 (33.3%) on a small cohort; Fedify contributes 9 / 31 (29.0%) across a larger sample. See the [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r136-mastodon-41779-multi-column-scrollbar-gutter-2026-11-25) for all project counts.

## R137 Mastodon #41498 FormatJS plural rules, 2026-11-25

Reviewed [Mastodon commit d4a35e47bf3cd590a1c10172aa6761420cc68295](https://github.com/mastodon/mastodon/commit/d4a35e47bf3cd590a1c10172aa6761420cc68295), PR #41498. It moves `@formatjs/intl-pluralrules` from 6.4.0 to 7.0.4 with matching `bigdecimal` and locale matcher updates. Canonical FE already has 7.0.4 and the same resolved dependencies, so no additional change is needed.

## R138 Mastodon #41344 Renovate grouping, 2026-11-25

Reviewed [Mastodon commit 566d20a1fe065765c8a03195a0ac7f513eadf8f7](https://github.com/mastodon/mastodon/commit/566d20a1fe065765c8a03195a0ac7f513eadf8f7), PR #41344. It refines Mastodon's named Renovate groups and excludes their packages from its broad weekly dev-dependency group. Canonical FE's Renovate file has no named groups to protect, so this configuration change has no local counterpart.

## R139 Mastodon #41449 Ruby devcontainer image, 2026-11-25

Reviewed [Mastodon commit 1cdfcc0b6c809695084baf0a6eb3cbd75865964c](https://github.com/mastodon/mastodon/commit/1cdfcc0b6c809695084baf0a6eb3cbd75865964c), PR #41449. It changes Mastodon's Ruby devcontainer image from 4.0 to 4.1. Neither canonical repo has that Ruby devcontainer, so no image change applies.

## R140 Mastodon #41665 i18n-tasks update, 2026-11-25

Reviewed [Mastodon commit e55735fe6f9116ec6219e5d6446079ac53912463](https://github.com/mastodon/mastodon/commit/e55735fe6f9116ec6219e5d6446079ac53912463), PR #41665. This updates a Ruby i18n audit gem and its Rails translation checks. Our BE uses Elixir/Gettext and FE uses FormatJS, so Mastodon's gem and its key-specific ignore entries do not transfer.

## R141 Mastodon #41778 websocket-driver update, 2026-11-25

Reviewed [Mastodon commit 92a8ee79d0afaaa84a380ea050fe07a4fe0ab80e](https://github.com/mastodon/mastodon/commit/92a8ee79d0afaaa84a380ea050fe07a4fe0ab80e), PR #41778. It updates the Ruby `websocket-driver` gem and its `websocket-extensions` dependency. Neither repo uses this Ruby dependency; no corresponding lock entry exists in FE.

## R142 Mastodon #41731 Omniauth update, 2026-11-25

Reviewed [Mastodon commit d22b62ce067041b9e65afca7d8ddc1dec34e65d4](https://github.com/mastodon/mastodon/commit/d22b62ce067041b9e65afca7d8ddc1dec34e65d4), PR #41731. It updates Ruby Omniauth and Rack Protection. These are not dependencies of the Elixir BE or TypeScript FE, so no local update applies.

## R143 Mastodon #41443 Rolldown Babel plugin, 2026-11-25

Reviewed [Mastodon commit 5916fe5682b8527263c730cedb41a1efcb67a563](https://github.com/mastodon/mastodon/commit/5916fe5682b8527263c730cedb41a1efcb67a563), PR #41443. FE's Vite React plugin declares `@rolldown/plugin-babel` as an optional peer, but canonical FE does not install or configure that plugin. Updating Mastodon's direct Babel plugin and adding `artichokie` would add unused code here.

## R144 Mastodon #41647 Rollup visualizer update, 2026-11-25

Reviewed [Mastodon commit b141b611d16e258606fbd322d432d4a99c5c192c](https://github.com/mastodon/mastodon/commit/b141b611d16e258606fbd322d432d4a99c5c192c), PR #41647. Canonical FE already requests `rollup-plugin-visualizer` with `^7.1.3`, resolved to 7.1.3. No lock or manifest change is needed.

## R145 Mastodon #41775 Crowdin translations, 2026-11-25

Reviewed [Mastodon commit d96b67f624c6b25136a7f37187a4ad3b2805e452](https://github.com/mastodon/mastodon/commit/d96b67f624c6b25136a7f37187a4ad3b2805e452), PR #41775. The 90-file automated update removes Mastodon-specific translation IDs, including `status.remove_bookmark` and `link_preview.more_from_author`, across its locale catalogs and Rails translations. Those IDs are absent from canonical FE's locale sources and code; copying these catalog edits would not improve our translations.

## R146 Mastodon #41654 streaming ws dependency, 2026-11-25

Reviewed [Mastodon commit 7f932f08497b3c6d1471139d9c55b8df26d396fc](https://github.com/mastodon/mastodon/commit/7f932f08497b3c6d1471139d9c55b8df26d396fc), PR #41654. It updates `ws` in Mastodon's Node streaming service from 8.22.1 to 8.23.0. Canonical BE is Elixir and FE has no `ws` package in its manifest or lockfile, so there is no local dependency to update.

## R147 Mastodon #41657 streaming dotenv dependency, 2026-11-25

Reviewed [Mastodon commit eda544f25ed6d410f2b052543ef9f6050dec5b74](https://github.com/mastodon/mastodon/commit/eda544f25ed6d410f2b052543ef9f6050dec5b74), PR #41657. It updates `dotenv` in Mastodon's Node streaming service. Neither canonical repo declares or resolves `dotenv`, so no change applies.

## R148 Mastodon #41661 Vite React plugin, 2026-11-25

Reviewed [Mastodon commit 8e305357679e6b3cd9d25c83f916f16fe767a183](https://github.com/mastodon/mastodon/commit/8e305357679e6b3cd9d25c83f916f16fe767a183), PR #41661. Canonical FE already specifies `@vitejs/plugin-react` `^6.3.0` and resolves 6.3.0, so the update is already present.

## R149 Mastodon #41671 Stylelint 18, 2026-11-25

Reviewed [Mastodon commit 1b7d80876272e3086a3b1efebabaf581b19e70d6](https://github.com/mastodon/mastodon/commit/1b7d80876272e3086a3b1efebabaf581b19e70d6), PR #41671. This FE uses Stylelint and the standard SCSS config, so canonical FE now requests both at `^18.0.0`. The lock resolves 18.0.0 under the repository's one-week npm age gate. Its JSON config uses none of the removed v18 rules/options, and its style lint script scans only `src` and `tailwind`; Mastodon's Ruby formatter dependency and `tmp` exclusion are not needed here. Yarn 4.18.1 immutable install and the FE style lint completed with Node 26.12.1; the existing ESLint peer warning remains. This is a development-tool update only and does not alter runtime assets.

R137-R149 add 13 unique reviewed Mastodon commits and one implementation (R149). Three updates were already present; the remaining nine do not map to local dependencies, configuration or locale IDs. The current matrix is 2,043 total / 551 reviewed / 68 implemented / 1,492 remaining; Mastodon is 479 / 156 / 6 / 323. The [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r149-mastodon-commit-review-checkpoint-2026-11-25) has the full project table.

## R150 Mastodon #41672 Chromatic action digest, 2026-11-25

Reviewed [Mastodon commit 1847568eec6b4e702cbf461efaaa16d0e60bc132](https://github.com/mastodon/mastodon/commit/1847568eec6b4e702cbf461efaaa16d0e60bc132), PR #41672. It updates the pinned Chromatic GitHub Action in a Storybook workflow. Neither canonical repo uses Chromatic, so no workflow change applies.

## R151 Mastodon #41684 create-pull-request action digest, 2026-11-25

Reviewed [Mastodon commit 97a27369f97a20a6cedc181428e88a5d5b896f81](https://github.com/mastodon/mastodon/commit/97a27369f97a20a6cedc181428e88a5d5b896f81), PR #41684. It updates the pinned `peter-evans/create-pull-request` action in two Crowdin-download workflows. Neither repo has those workflows or uses that action.

## R152 Mastodon #41732 Lograge update, 2026-11-25

Reviewed [Mastodon commit 1d888c37087e7f670fc02506092ac9b95accb84d](https://github.com/mastodon/mastodon/commit/1d888c37087e7f670fc02506092ac9b95accb84d), PR #41732. It updates a Ruby Rails logging gem. Canonical BE is Elixir and FE is TypeScript; no Lograge dependency applies.

## R153 Mastodon #41776 AWS S3 Ruby SDK update, 2026-11-25

Reviewed [Mastodon commit 491b5b9b9224683d025468437453566b25cc136f](https://github.com/mastodon/mastodon/commit/491b5b9b9224683d025468437453566b25cc136f), PR #41776. Although the PR title says v1.243.0, the lockfile patch resolves `aws-sdk-s3` to 1.245.0 and also updates AWS Core, KMS and partition metadata. Our BE does not use the Ruby SDK, so this lock update does not transfer.

## R154 Mastodon #41733 Puma update, 2026-11-25

Reviewed [Mastodon commit b9e99ea202e04277a33fb323829947adc66f8af4](https://github.com/mastodon/mastodon/commit/b9e99ea202e04277a33fb323829947adc66f8af4), PR #41733. Its lock patch resolves Puma to 8.1.2 despite the title naming 8.1.1. This is the Ruby web server; our Phoenix BE does not use it.

## R155 Mastodon #41770 connection_pool update, 2026-11-25

Reviewed [Mastodon commit 62e86a7c16e19f441c4e5dbdc3b61631bd101e16](https://github.com/mastodon/mastodon/commit/62e86a7c16e19f441c4e5dbdc3b61631bd101e16), PR #41770. It updates the Ruby `connection_pool` gem from 3.0.2 to 3.0.3. Our BE uses different Elixir/OTP connection and pool libraries; no matching dependency is present.

## R156 Mastodon #41771 composer bottom spacing, 2026-11-25

Reviewed [Mastodon commit d718e0c6cb479bd227e89bacafb2359dfdedf3fb](https://github.com/mastodon/mastodon/commit/d718e0c6cb479bd227e89bacafb2359dfdedf3fb), PR #41771. Mastodon removes a `ResizeObserver` hook that tracked its inline composer height for a CSS spacing variable. Canonical FE's compose button opens a modal and has no matching height hook or CSS variable, so this layout correction has no local target.

## R157 Mastodon #41747 navigation search focus, 2026-11-25

Reviewed [Mastodon commit 71b9df8427de718b784708e774c0f7f828c9cda3](https://github.com/mastodon/mastodon/commit/71b9df8427de718b784708e774c0f7f828c9cda3), PR #41747. Its focus changes coordinate an open/close inline search panel with route changes and focus restoration. Canonical FE keeps a persistent sidebar search and a separate mobile route link; it has no equivalent inline-panel state or close callback to adapt.

## R158 Mastodon #41753 Crowdin translations, 2026-11-25

Reviewed [Mastodon commit 42947480c3b0150282959443674b93a1925fca7c](https://github.com/mastodon/mastodon/commit/42947480c3b0150282959443674b93a1925fca7c), PR #41753. This automated batch fills or edits Mastodon locale and Rails translation keys. Our FormatJS and Gettext catalogs use different message sets, so these language-specific strings cannot be copied as a matching patch.

R150-R158 add nine unique reviewed Mastodon commits and no implementation. The current matrix is 2,043 total / 560 reviewed / 68 implemented / 1,483 remaining; Mastodon is 479 / 165 / 6 / 314. The [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r158-mastodon-commit-review-checkpoint-2026-11-25) has the full project table.

## R159 Mastodon #41763 enlarge small-button hit areas, 2026-11-25

Reviewed [Mastodon commit 561aa33aba58783bfdecc6ceb24a103165b52c1a](https://github.com/mastodon/mastodon/commit/561aa33aba58783bfdecc6ceb24a103165b52c1a), PR #41763. Canonical FE's announcement pager has 8px dots spaced 8px apart. Added an 8px pseudo-element expansion on each dot, making the pointer target 24px square; adjacent targets meet without overlap. The source change and user-facing changelog entry are in canonical FE. The R159 build passed, but rollout is on hold: its artifact differs from live R120 by 802 added asset paths and 81 replacements. Only social-b was prepared; no node was drained and no live files were changed. The requested deployment scope is being clarified.

## R160 Mastodon #41766 larger link previews, 2026-11-25

Reviewed [Mastodon commit 12f5b593c91fbd6284d3f532fad192fdbf03d4bc](https://github.com/mastodon/mastodon/commit/12f5b593c91fbd6284d3f532fad192fdbf03d4bc), PR #41766. It adds a landscape-image LinkEmbedCard and changes Mastodon's author attribution layout. Canonical FE uses its own PreviewCard with a different provider/title/description model and no "more from author" row. No direct behavior can be transferred without redesigning the local preview.

## R161 Mastodon #41765 remove composer trigger animation, 2026-11-25

Reviewed [Mastodon commit c0fd84ee4a24293265382f85a44e5a32f8424380](https://github.com/mastodon/mastodon/commit/c0fd84ee4a24293265382f85a44e5a32f8424380), PR #41765. It removes height and transition animation from Mastodon's compact inline composer trigger. Canonical FE opens the composer as a modal and has no matching compact trigger animation.

## R162 Mastodon #41768 responsive post-media sizing, 2026-11-25

Reviewed [Mastodon commit c88905d550b70dbbd45efc995d6baa75c2cb8e8e](https://github.com/mastodon/mastodon/commit/c88905d550b70dbbd45efc995d6baa75c2cb8e8e), PR #41768. It changes Mastodon's media-gallery max-height at a container-width breakpoint. Canonical FE already computes gallery height from measured width and each attachment's aspect ratio, with explicit bounds for panoramic and portrait media. The target sizing behavior is covered by the existing layout; no additional breakpoint applies.

## R163 Mastodon #41769 beta version metadata, 2026-11-25

Reviewed [Mastodon commit 604f41b41ebea884778bcfe09fd904998f5257f3](https://github.com/mastodon/mastodon/commit/604f41b41ebea884778bcfe09fd904998f5257f3), PR #41769. This records Mastodon's v5.0.0-beta.2 release version and changelog. Canonical FE and BE have separate versioning and release notes; no runtime change applies.

## R164 Mastodon #41752 Ruby update, 2026-11-25

Reviewed [Mastodon commit 166fb24fa53c13f632513f2aafc42f4f0cdb50b2](https://github.com/mastodon/mastodon/commit/166fb24fa53c13f632513f2aafc42f4f0cdb50b2), PR #41752. Its Ruby runtime, Gemfile and Ruby setup actions have no counterpart in our Elixir BE or TypeScript FE.

## R165 Mastodon #41745 settings and sign-in styles, 2026-11-25

Reviewed [Mastodon commit aa80465660c6534a6d375f85c080b616801b7f01](https://github.com/mastodon/mastodon/commit/aa80465660c6534a6d375f85c080b616801b7f01), PR #41745. It restyles Mastodon's legacy settings and sign-in selectors. Canonical FE uses different components, utility classes and theme tokens; none of the changed selectors map cleanly, so no styles were copied.

## R166 Mastodon #41746 explicit hashtag follow button, 2026-11-25

Reviewed [Mastodon commit 5887c968e467fb6a6ec1d7c55741e0ccf4e4ea26](https://github.com/mastodon/mastodon/commit/5887c968e467fb6a6ec1d7c55741e0ccf4e4ea26), PR #41746. Canonical FE already presents an always-visible Follow hashtag toggle above eligible hashtag timelines for signed-in users. The follow/unfollow behavior is already available without adding a second control.

R159-R166 add eight unique reviewed Mastodon commits and one implementation (R159). R160-R166 do not add local behavior: their UI/model changes are either already covered or have no direct component counterpart. The current matrix is 2,043 total / 568 reviewed / 69 implemented / 1,475 remaining; Mastodon is 479 / 173 / 7 / 306. The [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r166-mastodon-commit-review-checkpoint-2026-11-25) has the full project table.
## R167 Mastodon #41741 reveal all content warnings in a thread, 2026-11-25

Reviewed [Mastodon commit 7077abcc308926a52eb562181cbb0ce90e48ac87](https://github.com/mastodon/mastodon/commit/7077abcc308926a52eb562181cbb0ce90e48ac87), PR #41741. It adds a thread-level control to reveal or hide warnings across the selected post, ancestors and descendants. Local thread cards expose per-post visibility controls and are virtualized; a safe equivalent needs thread-scoped reveal state propagated through those cards. No change was made in this review.

## R168 Mastodon #41301 moderation log hashtag label, 2026-11-25

Reviewed [Mastodon commit 2e72093caac951dae542b8c94788071bbf454566](https://github.com/mastodon/mastodon/commit/2e72093caac951dae542b8c94788071bbf454566), PR #41301. It adds the English label for Mastodon's `update_tag` moderation-log action. The local moderation log schema and message catalog do not contain that action key, so no translation change applies.

## R169 Mastodon #41743 revert default content warning setting, 2026-11-25

Reviewed [Mastodon commit 57e2c2ef5159d581dd561c05f7365b48fcaefb6d](https://github.com/mastodon/mastodon/commit/57e2c2ef5159d581dd561c05f7365b48fcaefb6d), PR #41743. It removes a Rails server setting and the related Mastodon composer default. Canonical BE has no matching setting or API field; FE's spoiler toggle and per-draft flags remain separate, so there is nothing to revert locally.

## R170 Mastodon #41742 Safari read-more overflow, 2026-11-25

Reviewed [Mastodon commit 8daca7332e73ab719be5332ed3d71290b574e214](https://github.com/mastodon/mastodon/commit/8daca7332e73ab719be5332ed3d71290b574e214), PR #41742. It adjusts Mastodon's overflow detection for Safari and vertical writing. Canonical FE has its own intrinsic-height threshold and Mongolian writing-mode handling; it does not use the horizontal overflow check changed upstream. No matching condition could be adapted without changing the local collapse policy.

## R171 Mastodon #41739 rollup-plugin-gzip update, 2026-11-25

Reviewed [Mastodon commit 1004fa360e2e8115fc4731342b6375e848b826fd](https://github.com/mastodon/mastodon/commit/1004fa360e2e8115fc4731342b6375e848b826fd), PR #41739. The FE manifest and lockfile do not include `rollup-plugin-gzip`; Vite's current output path does not use this plugin. No dependency update applies.

## R172 Mastodon #41730 collapsible navigation sidebar, 2026-11-25

Reviewed [Mastodon commit 7e827d8e5e5983bfb47ab3430af819ee2c29aa1d](https://github.com/mastodon/mastodon/commit/7e827d8e5e5983bfb47ab3430af819ee2c29aa1d), PR #41730. This changes Mastodon's desktop navigation into a persistent collapsible panel. Canonical FE has a fixed desktop navigation and a separate mobile drawer; adopting the state, persistence and responsive layout would be a larger navigation redesign rather than a local patch. No change was made.

## R173 Mastodon #41677 react-easy-crop update, 2026-11-25

Reviewed [Mastodon commit 4dd6ef330e2d1b28f3ae54391e27c92fea58e073](https://github.com/mastodon/mastodon/commit/4dd6ef330e2d1b28f3ae54391e27c92fea58e073), PR #41677. `react-easy-crop` is absent from canonical FE's manifest and lockfile, so the dependency update does not apply.

## R174 Mastodon #41738 preserve sensitive state with content warnings, 2026-11-25

Reviewed [Mastodon commit 8634e40f45d33c406b7686687ecd4b57d47b4809](https://github.com/mastodon/mastodon/commit/8634e40f45d33c406b7686687ecd4b57d47b4809), PR #41738. This guards status submission so a content-warning state also marks the post sensitive. Canonical FE had a real split-state path: editing a post with warning text enables `spoiler`, while the separate `sensitive` flag can remain false; draft hydration also restores them independently. The submit payload now sends `compose.sensitive || compose.spoiler`, preserving the warning on the API request. The fix and FE changelog entry are in canonical FE.

R167-R174 add eight unique reviewed Mastodon commits and one implementation (R174). R167-R173 have no direct, safe local patch or dependency to update. Including R159-R174, these sixteen commits add two implementations: the R159 announcement hit target and the R174 sensitive-state guard. Current totals are 2,043 total / 576 reviewed / 70 implemented / 1,467 remaining; Mastodon is 479 / 181 / 8 / 298. The [matrix follow-up](UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md#r174-mastodon-commit-review-checkpoint-2026-11-25) has the full project table.

## R175 Mastodon #41734 Crowdin translations, 2026-11-25

Reviewed [Mastodon commit c19eeaf389682c8fd29b8893a14507b4bf389811](https://github.com/mastodon/mastodon/commit/c19eeaf389682c8fd29b8893a14507b4bf389811), PR #41734. This generated update changes 109 locale files and removes obsolete Mastodon message IDs. Canonical FE has a separate FormatJS catalog and many of those IDs are not used here; no locale batch was copied.

## R176 Mastodon #41673 Axios update, 2026-11-25

Reviewed [Mastodon commit d51885b01ed974dd8e6f3e4a3da1cee9fef2dd96](https://github.com/mastodon/mastodon/commit/d51885b01ed974dd8e6f3e4a3da1cee9fef2dd96), PR #41673. Canonical FE does not declare or resolve Axios; its network clients use the existing Fetch-based API layer. No dependency update applies.

## R177 Mastodon #41696 Sass patch update, 2026-11-25

Reviewed [Mastodon commit e5978abd1879d99325c1c28e52b7cb34eac2ac1d](https://github.com/mastodon/mastodon/commit/e5978abd1879d99325c1c28e52b7cb34eac2ac1d), PR #41696. Canonical FE resolves Sass 1.108.1 under the `^1.106.0` range. The FE range and lock now advance to 1.108.2, a directly applicable stylesheet-tool patch release.

## R178 Mastodon #41707 jsdom update, 2026-11-25

Reviewed [Mastodon commit 848ffb14d29e589278752415e4ab40447f32ff31](https://github.com/mastodon/mastodon/commit/848ffb14d29e589278752415e4ab40447f32ff31), PR #41707. The update is in Mastodon's separate Node streaming workspace, moving its jsdom 31.0.0 to 31.0.1. Canonical FE uses jsdom 30.1.3 for its own test environment; this is a different package owner and major line, so no update was copied.

## R179 Mastodon #41726 direct-message presentation, 2026-11-25

Reviewed [Mastodon commit fef433bfe5c808fd0a6a39b7057479038b2b47f7](https://github.com/mastodon/mastodon/commit/fef433bfe5c808fd0a6a39b7057479038b2b47f7), PR #41726. It adds private-message badges and styling to Mastodon's status cards and changes a visibility label. Canonical FE presents direct statuses through its dedicated Direct messages timeline and conversation rows, and already labels direct status pages; this mixed-card design has no matching local state.

## R180 Mastodon #41722 Safari 15 regex compatibility, 2026-11-25

Reviewed [Mastodon commit 6a66a872f09316ad6dbe06faf494c6945dd17625](https://github.com/mastodon/mastodon/commit/6a66a872f09316ad6dbe06faf494c6945dd17625), PR #41722. Canonical FE imports `@agulbra/uts58` in its compose URL counter, and version 0.2.6 compiled a negative lookbehind that Safari before 16.4 rejects while loading the module. The FE now uses a Yarn patch that moves the preceding-codepoint check out of the regex and handles UTF-16 surrogate pairs. Mastodon's separate mention matcher already has a capture-group form locally, and the FE already provides a `crypto.randomUUID` fallback. No other part of the upstream patch was needed.

## R181 Mastodon #41728 ActivityPub featuredCollections context, 2026-11-25

Reviewed [Mastodon commit 5b74d40fa9cfff8bf02e11df5eabdca11a0956b8](https://github.com/mastodon/mastodon/commit/5b74d40fa9cfff8bf02e11df5eabdca11a0956b8), PR #41728. It adds the FEP-7aa9 JSON-LD term for Mastodon's `featuredCollections` actor property. Canonical BE currently emits the standard `featured` collection and has no `featuredCollections` model or serializer field, so no unused context term was added.

## R182 Mastodon #41727 custom-feed form semantics, 2026-11-25

Reviewed [Mastodon commit 4c9f504a61f9935c38ed8a3644e5d45197a9b357](https://github.com/mastodon/mastodon/commit/4c9f504a61f9935c38ed8a3644e5d45197a9b357), PR #41727. Mastodon makes its shared `FormStack` render a native form for list creation. Canonical FE's list create and edit screens already use the shared `Form` wrapper, which renders a `<form>` and handles submission. No change was needed.

R175-R182 add eight unique reviewed Mastodon commits and two implementations (R177 Sass 1.108.2 and R180 Safari-safe UTS58 extraction). R175, R176, R178-R179 and R181-R182 need no local change or are already covered. The FE immutable install and production build passed; no tests were run. Current totals are 2,043 total / 584 reviewed / 72 implemented / 1,459 remaining; Mastodon is 479 / 189 / 10 / 290.
<!-- end of UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md -->


## R183-R190 Mastodon commit review, 2026-11-25

Checked all eight full commit SHAs and PR receipts before retrieving or classifying their patches; R183-R190 are fresh and unique.

- R183 [#41721](https://github.com/mastodon/mastodon/commit/2006e1b06eadf6f2b233ff840793964462777ba5) is a 23-file content-warning composer and media redesign. Its sensitive AND spoiler submit expression is older than R174 and would regress warning-only drafts. Canonical FE retains R174's sensitive OR spoiler submit guard; the remaining UI layout and image-grid changes have no direct counterpart.
- R184 [#41720](https://github.com/mastodon/mastodon/commit/a357407bb1bb8e878f4a6e406ea309058b8dd4d7) updates Ruby ipaddr 1.3.0 to 1.3.1 in Gemfile.lock. No local Ruby runtime or Gemfile exists.
- R185 [#41719](https://github.com/mastodon/mastodon/commit/a02f5137b7eee77a60b2fa3e5ffaee38e313dfab) is an automated Crowdin update across 90 Mastodon locale files. Canonical FE's FormatJS catalogs use a different message set, so these entries were not copied.
- R186 [#41725](https://github.com/mastodon/mastodon/commit/ba282c5f530b9a9777413b1afdd23e43788f0ebd) changes the Mastodon status-page bookmark label to Save post. Canonical FE uses shared Bookmark messaging in status action menus and has no matching standalone status-page action.
- R187 [#41724](https://github.com/mastodon/mastodon/commit/a29dcd8474ba9ec537eda3803db66ea7bcbc8b9f) restores a gallery-level Show media button for Mastodon's media-filter warnings. Canonical FE already exposes Show Content in its shared sensitive overlay and passes that visibility state through StatusMedia to MediaGallery. Its filter-warning state is not present locally.
- R188 [#41713](https://github.com/mastodon/mastodon/commit/4e9a7667927253a22290fde0f8d5ec7337ecf5d2) passes server-configured poll answer limits to the input. Canonical FE already reads max_characters_per_option from instance configuration and uses it as the poll answer maxLength.
- R189 [#41715](https://github.com/mastodon/mastodon/commit/43126b21dbb21fefe2e61849372bcf5375720507) restructures Mastodon's floating/minimized composer for a centered desktop overlay. Canonical FE opens ComposeModal through its shared centered Modal and has no floating or minimized composer state.
- R190 [#41690](https://github.com/mastodon/mastodon/commit/85239dd68c967249d78fa40923d558d3098145a3) restyles Mastodon's Rails/Haml admin layout. Canonical FE admin uses React Column/AdminTabs and utility classes; these selectors and templates do not exist locally.

The matrix reconciliation found that R127 Mastodon #41783's lint dependency update was included in the aggregate implementation total but omitted from the Mastodon project cell beginning at R130. The historical matrix rows from R130 through R182 now include it. This changes no aggregate count.

R183-R190 add eight reviewed Mastodon commits and zero implementations. The current matrix is 2,043 total / 592 reviewed / 72 implemented / 1,451 remaining; Mastodon is 479 / 197 / 11 / 282. No FE or BE source change was needed in this batch, so there was no build or deployment. The R182 FE artifact remains unstaged while the earlier full-artifact rollout scope question is unresolved.

## R191-R198 Mastodon commit review, 2026-11-25

Checked the full SHA, PR number and prior disposition receipts for each commit. R191-R198 are eight fresh commits.

- R191 [#41711](https://github.com/mastodon/mastodon/commit/baa74d271b5fc736e9ff5bef37c0a70310915ce1) changes the content-warning icon. Canonical FE already uses eye and eye-off icons to show the current reveal state; no additional change was needed.
- R192 [#41686](https://github.com/mastodon/mastodon/commit/03ab689b287ddb03613df497b3bbfeb748384d37) adds inline search state to Mastodon's navigation. Canonical FE has a separate sidebar search route and navigation structure, so this is not a direct port.
- R193 [#41710](https://github.com/mastodon/mastodon/commit/cf38b595eaf2c33cfe80821fbb648e201273601f) reverts passing extra text to the Web Share API. Canonical FE now shares only the post URL from `status-action-bar.tsx`; the FE changelog records the behavior.
- R194 [#41709](https://github.com/mastodon/mastodon/commit/d71dc4476e8a3b3409a4b2b137d44e87144f64a9) adjusts a border on Mastodon's Overview page. Canonical FE has no matching page layout or selector.
- R195 [#41682](https://github.com/mastodon/mastodon/commit/2352095719ffd9fa5f7dd5d016c0ac36b93d6062) fixes Mastodon-specific navigation structure; its sidebar architecture does not map to canonical FE.
- R196 [#41669](https://github.com/mastodon/mastodon/commit/4ad902da0864457324c35d75797d15dd9f7c8d13) tweaks Mastodon's mini-navigation items. Canonical FE uses separate desktop and mobile sidebars.
- R197 [#41667](https://github.com/mastodon/mastodon/commit/06ae91c8ac451a075fecf0da87624f6f9636c0b9) updates Mastodon's navigation structure and translations. The component model and message catalog differ locally.
- R198 [#41695](https://github.com/mastodon/mastodon/commit/63bae1bf77699657d7277c2c114b6339c7fe394c) is an automated Crowdin locale batch. Canonical FE uses a different FormatJS catalog, so the generated Mastodon entries were not copied.

R191-R198 add eight unique reviews and one implementation (R193). Current totals are 2,043 total / 600 reviewed / 73 implemented / 1,443 remaining; Mastodon is 479 / 205 / 12 / 274. The R193 change is included in the canonical FE artifact deployed to social-b and social-a; see the R198 matrix checkpoint for artifact and live-verification receipts.

## R199-R210 Mastodon commit review, 2026-11-26

Checked the full SHA, PR number and commit URL against the inventory, audit, matrix and continuity receipts. R199-R210 are 12 unique commits.

- R199 [#41708](https://github.com/mastodon/mastodon/commit/68275370e168d7c9e6096685790df32e670b2ff3) updates Puma in Gemfile.lock from 8.0.2 to 8.0.3. The local BE has no Ruby runtime or Gemfile.
- R200 [#41692](https://github.com/mastodon/mastodon/commit/a8ff26c9c694787c9600c79bc367ec121058183b) updates AWS S3 Ruby dependencies. No local Ruby dependency applies.
- R201 [#41697](https://github.com/mastodon/mastodon/commit/dcf486a99b5939997a8dc84d7415a0e86aae1a05) updates WebAuthn, CBOR and COSE Ruby dependencies. No local Ruby dependency applies.
- R202 [#41699](https://github.com/mastodon/mastodon/commit/bf7092dfd96b0994c50b390b8574fdceaa91ed9b) corrects the share-menu label to Share. Canonical FE already uses its localized Share action label.
- R203 [#41698](https://github.com/mastodon/mastodon/commit/296ca2874f3b7c02e79d2041b54f352a392f17ba) hides a duplicate video reveal control when a parent control exists. Local StatusMedia and MediaGallery already share the parent sensitive-content control; Video has no second reveal toggle.
- R204 [#41656](https://github.com/mastodon/mastodon/commit/ff6ecfe7dfa9887f7ddbe0c7282cd29a99385598) adds Schema.org parent-item metadata for replies and adjusts quote URL selection. The local SchemaOrg provider already exists, so an equivalent `parentItem` field was briefly tried on social-b. Existing public status routes serve the SPA and production static FE metadata is disabled, so the provider does not affect those pages. The trial was reverted. Both live source files match the pre-trial SHA-256 `c2f9e1ad6ce538fac415d6971ef5dec47e66b1602e3fe4674fcaffffa85c70aa`; social-b's rollback archive remains at SHA-256 `52130e5c4e01acf548307e8e6e39c7f1291190247be68871cf8fc69b7876e2c2`.
- R205 [#41680](https://github.com/mastodon/mastodon/commit/8a5d4191fc5f7a222df1619fb6955e5545c218e2) adds Mastodon Collections limits to its instance serializer. Canonical FE and BE have no matching collections model or UI.
- R206 [#41679](https://github.com/mastodon/mastodon/commit/98a4114740439e2c535c9636e68bcf43c2d758f2) adds a forced composer submit for modal confirmation flows. Canonical FE already has its own force flag for missing-description confirmation; Mastodon's private-quote notification flow differs.
- R207 [#41681](https://github.com/mastodon/mastodon/commit/d642daf5687f9b96c86a29193a8e4ea8873e601f) fixes a Safari 17 grid-row issue in Mastodon's reply-line CSS. Canonical FE has no matching grid layout or selector.
- R208 [#41032](https://github.com/mastodon/mastodon/commit/f965a5fea8dda6a163ea3d5a1fbecfe5c8de81c4) adds status text to Web Share content. Canonical FE deliberately shares only the status URL per R193.
- R209 [#41663](https://github.com/mastodon/mastodon/commit/6d3906f8d42a696e85e32e724ff25be080398a5e) adjusts Mastodon's column-header spacing. Canonical FE has no matching column-header structure.
- R210 [#41649](https://github.com/mastodon/mastodon/commit/28a07d9075cf4329bb2bc11573be973ff46b1611) adds a mobile header shadow to Mastodon's layout. Canonical FE has no matching selector or layout.

R199-R210 add 12 unique reviews and zero retained implementations. Current totals are 2,043 / 612 reviewed / 73 implemented / 1,431 remaining; Mastodon is 479 / 217 / 12 / 262. The temporary R204 trial is not counted as implemented. No FE or BE source change remains from this batch. The R198 FE artifact remains the deployed canonical FE on both nodes.

## R211-R268 Mastodon and Pleroma review, 2026-11-29

The 58 fresh commits since the stored heads were reviewed once: 55 Mastodon commits through `b883ea22f980049fbcde03bd4e4e82a7bc22470f` and three Pleroma commits through `aea24a97c41525780e3911ea219b7d2851f5062f`. The per-commit SHA, date, subject, URL, review ID, status and disposition are recorded in [UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv](UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv). No prior commit was reopened. Non-ActivityPub Discourse remains excluded.

Two changes were useful locally:

- R231 adapts [Mastodon #41919](https://github.com/mastodon/mastodon/commit/5d17dcdfb5e152a461f971070a7573695cefb315) by allowing shared modal action buttons to wrap on narrow screens. The FE changelog records the responsive behavior.
- R266 adapts [Pleroma #8074](https://git.pleroma.social/pleroma/pleroma/commit/273a492dac77555815be1ce70eda94324417c906): account owners can set and read the language used for account emails. The BE casts and documents `language` and returns it only in the owner's Pleroma source settings. The FE exposes a separate email-language preference without changing display language. R267 is changelog-only; R268 is the merge.

The other 56 commits are dispositioned in the TSV. Several FE tool updates are applicable but remain deferred by the existing one-week package-age gate: eslint-plugin-jsdoc, Yarn, TypeScript ESLint, FormatJS plural rules and rollup visualizer. Other commits are Rails/Ruby/admin/test changes, translations from a different catalog, behavior already present locally, or features without a matching local model or component.

Canonical FE checks passed: `corepack yarn check`, `corepack yarn lint:js` and production build. The changed BE files passed `mix format --check-formatted`. Both production nodes passed `MIX_ENV=prod mix compile --warnings-as-errors` and `build_scripts/unfathomably-runtime-check.exs`. No migrations or tests were run.

Deployment `uf-upstream-r211-r268-20261129T0202Z` rolled social-b, then social-a. BE rollout overlaid only `user.ex`, `account_operation.ex`, `account_view.ex` and `CHANGELOG.md`, preserving other live source. Both nodes have matching hashes for those four files and are active with zero systemd restarts. Their scoped BE rollback archive SHA-256 values are social-b `6dcaec8de4b8a614082aaf7e3e4a7a931d3fa05968875ca824f9129b818679d9` and social-a `7c72584ab6091de7db9ead50710c8221b420fd11212d5ce0b12a43f359c1479d`.

The same immutable FE artifact was installed on both nodes. Archive SHA-256: `47705e0c18b7c26e081d4b26e1ab2eea507e8c2d2132750b1d03e99d6ca94792`; LF and ordinal-sorted manifest SHA-256: `cbd021663c1ab8225ffe6a91b3662b173d60ff198649d3029c52a766e2fb3981`. The 1,982 manifest paths consist of 1,082 unchanged files, 88 replaced files and 812 new files; no live paths were removed. The scoped FE rollback archives are social-b `37b4cedaf9f499ac2a549117c65bf5e3b685877ab80fa2129ae6ff04d9c97508` and social-a `35a4da4d064dfbe4cdce10d2d0bb6cd0fea981032d041ae185dd9964234d67e8`.

Both nodes passed the complete 1,982-path static SHA-256 check and returned HTTP 200 for root, entry bundle, lazy JavaScript chunk, service worker, preferences route and `/api/v2/instance`. The public site returned HTTP 200 for root, entry bundle, service worker, preferences route and instance API. Both `/readyz` responses report the correct node, healthy database and replicated media, with two connected nodes. The recorded `/readyz` 503s occurred while a node was intentionally drained. Social-b also logged reconnect attempts after remote Nostr relay 503 responses; its service remained active and ready, with no HTTP 500 observed.

The FE package preflight initially rejected a Windows culture-sorted manifest before extraction. It was regenerated in ordinal path order with LF endings and passed on both nodes before rollout. No live FE path changed during that rejected preflight. Temporary upload and extraction directories were removed after deployment; rollback archives remain.

The backend deployment was intentionally scoped because canonical and live BE source already differed outside these four target files. This record does not claim full canonical/live BE source parity.
## Post-R268 head and receipt check, 2026-11-29

- Mastodon `main` remains at `b883ea22f980049fbcde03bd4e4e82a7bc22470f`; Pleroma `develop` remains at `aea24a97c41525780e3911ea219b7d2851f5062f`. Both official refs match the R268 checkpoint, so there are no fresh upstream commits in this check.
- Inventory SHA `ae95d7a321b2604b0bc69fcdafcfb4e5ba4ba6a8` is a feature commit for Pleroma #8062, merged as `750047fd12dcc16cc9f78257dd6a2fb8f538c40d`. The #8062 review already recorded above covers it. Local `StatusView` returns `nil` when it cannot load the parent Create activity, and `safe_render_many` filters nil results. No source change applies.
- I fetched and read this feature diff before mapping it to the existing PR receipt. This is a repeat of the existing #8062 review, not a new review or implementation. Future candidates must be mapped from branch SHA to merge/PR receipts before a patch is fetched.
- The user-approved full canonical FE artifact from `uf-upstream-r211-r268-20261129T0202Z` was already installed on both nodes. Direct reads now show matching `index.html` SHA-256 `1d753675aaa164b55977fe12330545c3a1460e3cb908a6482d699fdc8ee79d80` and `sw.js` SHA-256 `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`; both `/readyz` responses report the correct node, ready state, healthy checks and 2/2 peers. No second rollout was needed.
- No source, tests, migrations, or implementation counts changed in this check. The matrix remains at the R268 counts below.

## Pleroma SHA and PR receipt join, 2026-11-29

The 217-row Pleroma SHA crosswalk maps the saved inventory to 52 upstream PR histories. Before selecting another SHA, the historical audit, matrix follow-up, saved review artifacts, and continuity ledger were searched by full and abbreviated SHA, PR number, and PR URL.

Three apparent gaps were already covered by earlier PR-level work and are now marked in the crosswalk:

- #8029: two rows have prior shared-inbox review evidence in the continuity ledger. No patch was fetched again.
- #8040: 24 rows map to the prior built-in search review and native account/status search work recorded in this audit and the matrix follow-up. No patch was reopened.
- #8065: the merge SHA has a direct review receipt; its five branch rows have a prior PR-level disposition not to adopt the unbounded in-memory upload parser. No patch was reopened.

The broader SHA-prefix search found 125 of 217 inventory rows in review records. Ninety-two rows have no SHA-prefix match: 11 first-parent PR merge rows and 81 feature-branch commit or merge rows. If the 11 PR-level merge records are joined to the stored count, twelve additional rows are still needed to reconcile the recorded 148 reviewed Pleroma commits. That row-level bridge is unresolved. The recorded Pleroma remainder of 69 is matrix arithmetic, not a verified unique unreviewed queue.

The crosswalk marks the 32 rows in #8029, #8040, and #8065 as prior PR receipts, with #8065's merge marked as a SHA receipt. No commit was reviewed or counted again in this checkpoint. Project counts remain unchanged. No source, tests, builds, or deployments changed.

## R269 Mastodon #41306 PgHero dependency screen, 2026-11-29

Inventory SHA 2bc820fb8426465a4e8c33df3bb3ae415cf2b12f is Mastodon PR #41306, titled "Update dependency pghero to v4.1.0". The inventory records one changed project file. Expanded searches found no prior full or short SHA, PR number, PR URL, or subject receipt in the canonical review documents, saved review artifacts, or continuity ledger.

The local BE and FE dependency manifests have no pghero reference. Upstream Mastodon declares pghero as a Ruby gem and mounts its PgHero engine from the Rails routes. This dependency bump has no matching Elixir or FE package to adapt, so it was screened as inapplicable without fetching the patch. No source or changelog change applies.

This adds one explicit inapplicability disposition, not a patch-level review or implementation. Counts are Mastodon 534 total / 273 dispositioned / 13 implemented / 261 remaining; overall 2,101 / 671 / 75 / 1,430. No tests, build, or deployment were run.

## R270 Mastodon #41304 Crowdin locale review and FE adaptation, 2026-11-29

Mastodon commit 97d0e65bd9036f7ce0a423b13bd667cb515bd42f (PR #41304) is a 32-file Crowdin synchronization (+1,650/-83). Full and abbreviated SHA, PR number, URL, and subject searches found no prior review receipt. The upstream change mixes Rails locale YAML with seven frontend locale JSON files.

Compared the seven frontend catalogs with the canonical FE English message IDs and the corresponding Bengali and Italian catalogs. Three IDs overlap: Bengali account.follows_you, Italian account.copy, and Italian status.copy. Italian account.copy already matches upstream. Adapted the Bengali follows-you badge to the more respectful verb form and changed the Italian copy action to the clearer wording used for copying a post link. The remaining upstream strings are Rails-only or have no matching local message ID.

Implemented in canonical FE src/locales/bn.json and src/locales/it.json; CHANGELOG.md records both user-visible wording changes. No BE behavior applies. The source changes are included in the canonical FE artifact deployed under `uf-upstream-r270-20261129T0509Z`.

Counts after R270 are Mastodon 534 total / 274 reviewed / 14 implemented / 260 remaining; overall 2,101 / 672 / 76 / 1,429. Pleroma remains 220 / 151 / 43 / 69; its 69 is still arithmetic because the twelve-row SHA/receipt join gap is unresolved.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 274 | 14 | 260 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **672** | **76** | **1,429** |

Pleroma contributes the most adaptations by count (43). Among platforms with at least 30 reviewed commits, Fedify has the highest implementation share (9/31, 29.0%), narrowly above Pleroma (43/151, 28.5%). Discourse ActivityPub is 1/3 (33.3%), but that three-commit cohort is too small for a stable rate comparison. Gancio is 6/38 (15.8%), Mbin is 3/14 (21.4%), and Mastodon is 14/274 (5.1%); this locale commit raises Mastodon's useful adaptation count by one. Non-ActivityPub Discourse is excluded.

No tests were requested or run. The production FE build and social-b-then-social-a deployment evidence follows.

The canonical FE production build passed with Node 26.12.1 and Yarn 4.18.1. Its immutable package contains 1,982 paths / 40,557,348 bytes; the manifest SHA-256 is `5f64eac7cc0219ad8fc768abadc09f6bea2f26a26d2211fe6e747c08a86306a7` and the archive SHA-256 is `69c9feb1ebddc7b74498102136085a0548b697c3ac00b79d09bf5dbe154d9a0e`.

Deployment `uf-upstream-r270-20261129T0509Z` installed the same artifact on social-b, then social-a. Both nodes' live 1,982-path manifests match the artifact. `/index.html` returned the manifest SHA-256 `f761067e7b9df87bab0bcb9eed8ed81d370b9b801f3787dbcc59a95aec2f9d43`; entry bundle `packs/index-D-Z5vhLP.js` SHA-256 is `56bd4b61e7720383735258ab05035ac28978cfa5e6d2958ff7e9c4e3cbb2a3e9`; lazy chunk `packs/js/Bech32Redirect-O_bBI5oK.js` SHA-256 is `581dec9aa96360c6c6553871495cc1ae4f41c8ca6ec99e3d401013b9cfa242ee`; and `sw.js` SHA-256 is `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.

Direct A/B and public checks returned HTTP 200 for the rendered root, static index, entry and lazy bundles, service worker, `/settings/preferences`, `/api/v2/instance`, and health/readiness routes. The rendered `GET /` body is 24,128 bytes with SHA-256 `3c1f4a3ee675fc61a1cbf6a0af801835de92673626856aafa7dd155f1a91e0bc`; it is distinct from the 2,128-byte static `/index.html`, but consistently references the expected entry on all three surfaces. The verifier now checks those two routes separately. Both nodes are ready with healthy database/media checks and two connected nodes. The deployment-window journal scan found no HTTP 500, static-file miss, controller failure, or error-level entries. No backend restart or migration occurred.

Scoped rollback archives remain and their hashes were rechecked: social-b `2818005c85dbd57d177f0c8c60927e68d24a50e251753ffecb4d856e7ffa57cf`; social-a `fdcd2e30f9806e4a1de8bc9226c5b64a2752471369e1d083aa8db573e96304d1`. Remote private stage, upload, and helper files were removed after verification. No tests were run.

## R271-R277 Mastodon review and profile action fix, 2026-11-29

The official Mastodon `main` and Pleroma `develop` refs remain at `b883ea22f980049fbcde03bd4e4e82a7bc22470f` and `aea24a97c41525780e3911ea219b7d2851f5062f`; no commits appeared after the R268 head check. The full/short SHA, PR, URL, and subject search found no earlier disposition for these seven Mastodon commits. Each unique receipt and result is in the delta TSV.

- R271, Mastodon [#41327](https://github.com/mastodon/mastodon/commit/de5ff228c623cb40aceadc9325aad7af138e6f3a): the upstream floating composer uses resize tracking to keep multi-column timeline content visible. This FE opens its composer as a modal and uses a single-column timeline, so the overlap behavior has no local counterpart.
- R272, Mastodon [#41281](https://github.com/mastodon/mastodon/commit/5e47175110f20369506226262c08e9f6b4042c1f): its inverted-brand color tokens and `color-mix` changes target Mastodon theme variables absent from the local Tailwind theme.
- R273, Mastodon [#41284](https://github.com/mastodon/mastodon/commit/63aab0293cafcd77a664a986a1e091cd96528f6c): this updates a title in a hashtag-column settings modal. The local hashtag timeline has no such settings modal.
- R274, Mastodon [#41289](https://github.com/mastodon/mastodon/commit/104e14ea204e239ea85060d08b54c36614d9f76c): prevent the profile follow and message buttons from shrinking in a flex row. The local profile header has the same shrinkable action row, so canonical FE now sets `shrink-0` on both message controls and keeps the follow action wrapper from shrinking. FE `CHANGELOG.md` records the behavior.
- R275, Mastodon [#41290](https://github.com/mastodon/mastodon/commit/cc27ad74ff9a402d3ee1892ca7474a3cc75a7bab): the local preview card already selects `provider_name` or the URL hostname and does not use `author_name`.
- R276, Mastodon [#41285](https://github.com/mastodon/mastodon/commit/69249c5b810c2c6425bfca14626fe98eb7328a59): local muted statuses already omit focusability and keyboard handlers; the search hotkey already targets `input#search`.
- R277, Mastodon [#41311](https://github.com/mastodon/mastodon/commit/529f6ba19b4741dbeeba4cfad2d20f682b4ea7f4): screened without patch fetch because canonical FE already uses patched `@agulbra/uts58` 0.2.6, newer than upstream's 0.2.5 update.

Counts after R277: Mastodon 534 total / 281 reviewed / 15 implemented / 253 remaining; overall 2,101 / 679 / 77 / 1,422. Pleroma remains 220 / 151 / 43 / 69, with the remaining count still arithmetic because the twelve-row SHA/receipt join gap is unresolved. The full project matrix and current usefulness comparison are in `UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md`. Non-ActivityPub Discourse remains excluded. The official refs are unchanged, so this batch advances the saved inventory rather than discovering new head commits.

The canonical FE production build used Node 26.12.1 and Yarn 4.18.1. Immutable release `uf-upstream-r274-20261129T0611Z` contains 1,982 paths / 40,481,291 bytes; manifest SHA-256 `b64dc89faeb8a5244298369115ed560379d638ee13daa0697de826f2f4b975d0`; archive SHA-256 `c99253a38f3f1f36dcfc5168015fe67e9581aa61e05dda9e2e1cc0519ab17ecb`. Yarn reported existing peer-dependency warnings; the production build passed, and no tests were run. Against the R270 package, 801 old content-addressed paths were replaced by 801 new paths and 264 same-name paths changed. The overlay installed 1,065 paths (801 new, 264 replaced) and removed no live paths.

The identical artifact rolled social-b then social-a. Both nodes verified all 1,982 manifest paths. Direct A/B and public requests returned HTTP 200 for `/`, `/index.html`, the entry bundle `/packs/index-DWWT7Eaz.js`, lazy bundle `/packs/js/Bech32Redirect-O_bBI5oK.js`, `sw.js`, `/settings/preferences`, `/api/v2/instance`, and readiness. The static index SHA-256 is `1f6151931569eb72f90a556eca4189b080984c6ab137be00074be89e3f9ca3eb`; the rendered root returns a separate 24,128-byte response on all three surfaces. Both nodes report ready, healthy database/media/drain checks, and two connected peers. The deployment-window journal scan returned zero matches on each node. Scoped rollback archive SHA-256 values are social-b `917a8acd1a929d809769a60276cbc1263772cea4b5f73997239e6cc5b2499d1a` and social-a `b8ed995ae67bd0a71d8f76c0886f5f68be9f0ed4c2fef6ad1219c98bae6ce996`. Task-owned stage, upload, and helper files were removed after verification, reclaiming 66,840,971 bytes on each node. No BE source, restart, migration, or tests were involved.

## R278-R284 Mastodon review, 2026-11-29

Before patch retrieval, full SHA, short SHA, PR number, URL, and subject searches found no previous receipt for these seven commits. The official refs remain unchanged at Mastodon `b883ea22f980049fbcde03bd4e4e82a7bc22470f` and Pleroma `aea24a97c41525780e3911ea219b7d2851f5062f`.

- R278, Mastodon [#41338](https://github.com/mastodon/mastodon/commit/08941b303f2ba297ada70c3e646d600916403666): the patch spans quote/status content across the Mastodon advanced multi-column feed grid. The local UI has no equivalent feed grid.
- R279, Mastodon [#41337](https://github.com/mastodon/mastodon/commit/6cd740f515009226c89be35ac7b299e31f3102be): the patch revises Mastodon's indigo/lime/pink/orange/cyan theme token palette. The local Tailwind palette has no matching token system, so these design values do not transfer.
- R280, Mastodon [#41334](https://github.com/mastodon/mastodon/commit/ab17512e372cecdab0f35f3efec82dae7b118133): the upstream reply link avoids constructing a status route when the parent account object is unavailable. Local reply context uses a resolved account mention when available and otherwise shows a plain “Replying to post” label; it does not construct the broken route.
- R281, Mastodon [#41315](https://github.com/mastodon/mastodon/commit/c95c1104f30296558c1d7966283d4a9efd821aaa): screened as a Ruby-only lockfile bump from `sanitize` 7.0.0 to 7.0.1 and `crass` 1.0.2 to 1.0.8. Local BE uses `fast_sanitize`, and FE uses DOMPurify; the lockfile change has no portable behavior patch.
- R282, Mastodon [#41279](https://github.com/mastodon/mastodon/commit/5b7be7fad8dc23be18e3b282dc0e3f7180f2cc2d): local custom profile fields render in a separate profile panel, outside the clickable account-card links, so they do not create the nested verified-link case.
- R283, Mastodon [#41330](https://github.com/mastodon/mastodon/commit/bbc7ff7da4d8ee03d0bc8472dcb113a5c65aef14): the local FE does not use native `HTMLDialogElement.showModal()` or `requestClose()`.
- R284, Mastodon [#41328](https://github.com/mastodon/mastodon/commit/a783c09de8d86ecd55b0caf53c4aeb758d94dc96): the local bottom navigation already spans the viewport, sits at `bottom: 0`, and applies safe-area padding; its floating compose action sits above the bar.

No source change applied in this batch. Counts after R284 are Mastodon 534 total / 288 reviewed / 15 implemented / 246 remaining; overall 2,101 / 686 / 77 / 1,415. Pleroma remains 220 / 151 / 43 / 69, and its 69 is still arithmetic because the twelve-row SHA/receipt join gap is unresolved. Non-ActivityPub Discourse remains excluded.

## R285 Mastodon #41674 early screen, 2026-11-29

The full SHA, short SHA, PR #41674, commit URL, and subject were searched across the upstream audit, matrix, delta, and continuity ledger; no earlier review receipt was found. The fixed inventory marks this as a one-file configuration-only change to Mastodon's `i18n-tasks` setup. The canonical FE uses React Intl and there is no local `i18n-tasks` configuration, so there is no matching behavior or setting to adapt. Per the early-screen rule, the patch was not fetched. This is one screened Mastodon commit and no implementation.

Counts after R285: Mastodon 534 total / 289 reviewed / 15 implemented / 245 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 687 / 77 / 1,414. Pleroma remaining is still arithmetic pending the twelve-row SHA/receipt reconciliation. Non-ActivityPub Discourse remains excluded.
## R286 Mastodon #41678 translation batch, 2026-11-29

Before retrieving the patch, full SHA, short SHA, PR #41678, URL, and subject were checked across the audit, matrix, delta, and continuity ledger; no earlier receipt was found. The official patch adds or updates translations across Mastodon locale JSON and Rails YAML files. The local FE supports Catalan, Hebrew, Japanese, Polish, and Slovak, but its message inventory differs substantially: only 14 of the changed frontend message IDs overlap those local catalogs, and most changed keys describe upstream-only UI. The local FE has no Vietnamese catalog. No text was copied without native-language review; no source change or deployment applies.

Counts after R286: Mastodon 534 total / 290 reviewed / 15 implemented / 244 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 688 / 77 / 1,413. Pleroma remaining is arithmetic pending the twelve-row SHA/receipt reconciliation. Non-ActivityPub Discourse remains excluded.
## R287-R290 Mastodon behavior review and FE adaptations, 2026-11-29

Each commit's full SHA, short SHA, PR, URL, and subject was checked against prior receipts before patch retrieval. None had an earlier disposition.

- R287, #41668: the timestamp link in the shared account row had only the text-sized target. Canonical FE now uses balanced negative margins and padding on the timestamp link, widening pointer and touch access without moving neighboring text.
- R288, #41615: identical active toasts previously received unrelated generated IDs. Canonical FE now derives a bounded ID from severity, summary, and message identity so `react-hot-toast` upserts the same active notice. Long server messages retain generated IDs to keep internal IDs bounded.
- R289, #41664: Mastodon's media gallery/button/SCSS rewrite does not map to the local component tree. The local sensitive-content overlay already owns the show/hide control, and local gallery images use their own accessible description handling. No source change.
- R290, #41653: screened from metadata and local API evidence. The upstream `onMedia` button variant is absent; the FE uses separate button themes and Tailwind classes. The patch was not fetched.

FE `CHANGELOG.md` records R287 and R288. Both changes were built with the full canonical FE snapshot and deployed to social-b then social-a under `uf-upstream-r287-r288-20261129T0707Z`; the release receipt is recorded below.
## R291 Mastodon #41658 translation batch, 2026-11-29

The full SHA, short SHA, PR #41658, URL, and subject were checked across upstream review files and continuity state before patch retrieval; no earlier receipt was found. The patch changes Belarusian wording and adds locale entries for Catalan, Basque, and Turkish, alongside server-side locale YAML and Vietnamese translations. The local FE has no Belarusian or Vietnamese catalogs. The added Catalan, Basque, and Turkish message IDs are not referenced by canonical FE source. No translation was copied and no source change applies.

Counts after R291: Mastodon 534 total / 295 reviewed / 17 implemented / 239 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 693 / 79 / 1,408. Pleroma remaining is arithmetic pending the twelve-row SHA/receipt reconciliation. Non-ActivityPub Discourse remains excluded.
## R292-R294 Mastodon UI review, 2026-11-29

- R292, #41651: the patch embeds an emoji picker button in text fields. The local FE uses inline emoji suggestions and separate reaction pickers; there is no matching attached button or shared form-field behavior. No source change.
- R293, #41652: the 13-file inventory marks an icon replacement batch. Canonical FE uses Tabler SVGs and its own wrappers, with no Mastodon icon asset base. Screened without fetching the patch.
- R294, #41650: the patch adjusts Mastodon's global `scroll-padding-top` while inputs are focused. Canonical FE defines no matching scroll-padding or scroll-fade rule, so there is no existing behavior to adjust.

Counts after R294: Mastodon 534 total / 298 reviewed / 17 implemented / 236 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 696 / 79 / 1,405. Pleroma remaining remains arithmetic pending its twelve-row SHA/receipt reconciliation. The Mastodon matrix count is also arithmetic: the 382-row commit export does not yet join one-to-one with existing review receipts, so its raw unmatched row count is not being used as the remaining count. Non-ActivityPub Discourse remains excluded.

## R287-R288 FE build and HA rollout, 2026-11-29

The full canonical FE snapshot was built with Node 26.12.1 and Yarn 4.18.1. The immutable install and production build passed; Yarn reported the existing peer-dependency warnings. The 1,982-path artifact contains 40,546,218 bytes, with manifest SHA-256 `8bc1d56d34e5a539ea2315cf487cc80f44df979feb7f7e86d559729c93a3e1f1` and archive SHA-256 `91335676ecf7e9e7849ae98fafbccd26be1d94ec756158f123e4e7c2de067598`. The manifest entry bundle is `/packs/index-CVFqf-qS.js`; its SHA-256 is `ef558b589f1049f71fe004a3cf9b62e54c3bad744f121abcc8529a4c8b72aede`.

Deployment `uf-upstream-r287-r288-20261129T0707Z` rolled social-b first and social-a second. Each node installed 1,066 build-owned paths and verified all 1,982 manifest paths. Relative to R274, the package has 802 added hashed paths, 802 prior paths absent from the new manifest, and 264 changed same-path files. The overlay leaves the old unreferenced hashed assets in place. Scoped rollback archives remain on B (`dbb13edd3db215c3944a09866d528f8930115a46053ca73fc3f697626170e271`) and A (`92d21072f2697806be2a2b1f3296f07728af00fdb0cb623c52579aaca72fdf62`).

Direct A, direct B, and public checks returned HTTP 200 for the root, manifest-backed index, entry and lazy bundles, service worker, preferences route, and instance API. Both nodes ended ready with healthy database and media checks and two connected peers. Journal scans from `2026-11-29T07:16:41Z` found zero matching HTTP 500, static-file, controller, or error-level entries. Remote package uploads, staging trees, and helper scripts were removed; rollback archives were retained. No BE restart, migration, or test run was performed.

## R295-R300 Mastodon composer and UI review, 2026-11-29

Exact full-SHA, PR, URL, subject, and prior-receipt checks preceded patch retrieval. #41633 was excluded from this batch because its PR-level review receipt already exists; it was not fetched or recounted.

- R295, #41648: warning-only posts passed the local form's empty and length checks, and the backend already validates the body with its warning text. The compose action's empty-body guard still rejected the submit. Canonical FE now allows a nonempty active content warning through that guard. No backend source change was needed.
- R296, #41645: the local missing-description modal already closes and resubmits through the compose action. No matching modal bug.
- R297, #41634: local quoted media already uses shared `StatusMedia` and responsive `MediaGallery` rendering with lazy loading and descriptions. No transfer needed.
- R298, #41639: the custom-feed editor and onboarding search styling changes have no direct local component counterpart.
- R299, #41173: local report media and its toggle are sibling controls rather than a nested label, so the upstream event propagation bug does not apply.
- R300, #41631: local fetch, delete, mute, unmute, edit-source, and translation actions already dispatch request, success, and failure states.

Counts after R300: Mastodon 534 total / 304 reviewed / 18 implemented / 230 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 702 / 80 / 1,399. Pleroma's twelve-row and Mastodon's 382-row receipt joins remain unresolved, so remaining counts are matrix arithmetic rather than a verified queue. Non-ActivityPub Discourse remains excluded.

R295's FE change was built and deployed to social-b then social-a under `uf-upstream-r295-r300-20261129T0812Z`. Both nodes and the public site returned HTTP 200 for the root, entry, lazy chunk, service worker, preferences route, and instance API. Both nodes ended ready with two connected peers; each deployment-window journal scan reported zero matches. Scoped rollback archives remain on both nodes.

## R301-R306 Mastodon authentication, IME and search review, 2026-11-29

Exact SHA, PR, URL, subject and prior-receipt searches found no earlier disposition for these six commits. The upstream Mastodon and Pleroma refs remain unchanged. No earlier batch was reopened.

- R301, #41502: the local authentication plug rechecks the persisted password. Password reset revokes the OAuth authorization, and MFA challenge tokens cascade from that authorization. The upstream refactor exposes no missing local behavior.
- R302, #41608: this commit adds a WebAuthn enrollment flow. The local BE and FE have no WebAuthn implementation, so there is no narrow patch to port.
- R303, #41628: the local composer-search Enter handler could submit while an IME was still composing a character. It now returns for `isComposing`, `Process`, and key code 229. FE `CHANGELOG.md` records the change.
- R304, #40964: local RSS already emits existing absolute attachment URLs and does not generate the thumbnail URL shape changed upstream.
- R305, #41603: local notifications have no corresponding unread-bar layout.
- R306, #41600: local query edits change the text while preserving the active filter; submission reads that filter from state.

Counts after R306: Mastodon 534 total / 310 reviewed / 19 implemented / 224 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 708 / 81 / 1,393. The Mastodon 382-row and Pleroma twelve-row receipt joins remain unresolved, so remaining values are matrix arithmetic, not verified queues. Non-ActivityPub Discourse remains excluded.

The R303 FE source was built once from canonical HEAD `60052f1d879bf81b0bfa2948a50da672d7a8ffb7` and deployed as full artifact `uf-upstream-r301-r306-20261129T0906Z-fe`, social-b first then social-a. The artifact contains 1,982 paths / 40,546,686 bytes; manifest SHA-256 `21235a71957dcd5e68bfacd3b5304552dc58f08fb9a3e459a05b917078e26ba2`; archive SHA-256 `611f3f7fd2307768a1e6aeb8eafe73e10edc3fa87aeee355baba5f2f756c550b`; entry `/packs/index-Oo_PEBAf.js`, SHA-256 `f392175431c2da41cd8bee294ee2c3735107dd91eca1bfeb66da74071b87fa53`; service worker SHA-256 `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.

Direct A, direct B and public route checks returned HTTP 200 for root, index, entry bundle, lazy chunk, service worker, preferences route and instance API. Both nodes ended ready with two connected peers. Journal scans from `2026-11-29T09:15:00Z` returned `MATCH_COUNT=0` on both. Temporary stage, upload and helper files were removed (66,919,597 bytes per node); scoped rollback archives remain: social-a `a73a8653558e1bee2982c2f549008e59f4e14f6a39273fc95149b3063231c83b`, social-b `6df4b7935b586cb2c5123f71ecd61273fc4809a045fed2d2f1d1e19f45cc4e51d`.

The immutable install and production build passed with existing Yarn peer-dependency warnings. Tests were not run. No BE source change, restart or migration was needed.

## R307-R312 Mastodon crawler, text layout and translation review, 2026-11-29

Exact SHA, PR, URL, subject and receipt checks confirmed six new commits. #41633 was excluded because its earlier PR-level receipt already exists; it was not fetched or recounted.

- R307, #41642: live `robots.txt` disallows all paths to general crawlers, so Mastodon’s narrower default exclusions would not change current behavior.
- R308, #41646: local status-content collapse observes container resizing to recompute its height. Removing that observation would lose the local container-only resize behavior.
- R309, #41644: local column titles already truncate inside a `min-width: 0` flex row, and the header action area does not shrink.
- R310, #41643: compared 104 upstream locale files with 62 local catalogs; 15 changed message IDs overlap. Most removals are legacy navigation keys still used locally. The Chinese list-action wording change refers to Mastodon timelines, so no strings were copied.
- R311, #41605: spec-file reorganization only; no runtime behavior to adapt.
- R312, #41635: Mastodon legacy multi-column redesign styles have no matching local components or styles.

No source change was indicated by these six reviews. No build or deployment was needed; the latest live FE remains the verified R301-R306 artifact on social-b and social-a.

Counts after R312: Mastodon 534 total / 316 reviewed / 19 implemented / 218 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 714 / 81 / 1,387. The Mastodon 382-row and Pleroma twelve-row receipt joins remain unresolved, so remaining counts are matrix arithmetic, not verified queues. Non-ActivityPub Discourse remains excluded.

## R313-R318 Mastodon select contrast, profile actions and workflow review, 2026-11-29

Exact SHA, PR, URL, subject and receipt checks found six new commits. None required a source change.

- R313, #41491: Mastodon adjusts its form background token for readable native select options on Linux. Local select controls already specify themed backgrounds and foregrounds, and the shared Select supplies dark-mode colors; no missing local contrast fix was found.
- R314, #41531: request and system spec relocation only; no runtime change.
- R315, #41630: the local profile ActionButton already displays a text-labeled Unfollow state.
- R316, #41610: updates Mastodon Ruby setup dependencies; the local Elixir backend and TypeScript frontend have no corresponding Ruby setup action.
- R317, #41607: changes a version annotation in Mastodon Crowdin automation only; no local runtime behavior or matching workflow change.
- R318, #41629: Mastodon changes its wording from lists to custom feeds. The local profile control operates on actual lists, so its wording remains accurate.

No build or deployment was needed. The latest live FE remains the verified R301-R306 artifact on social-b and social-a.

Counts after R318: Mastodon 534 total / 322 reviewed / 19 implemented / 212 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 720 / 81 / 1,381. The Mastodon 382-row and Pleroma twelve-row receipt joins remain unresolved, so remaining counts are matrix arithmetic, not verified queues. Non-ActivityPub Discourse remains excluded.

## R319-R324 Mastodon media controls, translations and dependencies review, 2026-11-29

Exact SHA, PR, URL, subject and prior-receipt checks found six new commits. Two patches were reviewed in source detail; four dependency updates were screened against the local manifests and runtimes.

- R319, #41626: Mastodon adds media-specific button variants and a clearer add/edit alt-text action. Local upload media already uses dark overlay controls, shows a missing-description indicator, and exposes an inline description editor; no matching contrast or missing editor behavior was found.
- R320, #41621: the Crowdin patch changes 1,406 locale-key pairs across 104 upstream locale files. Sixty-two have local catalog counterparts and 312 changed key/catalog pairs overlap. Only two changed keys are referenced by local source: it removes confirmations.delete_list.message, which local list deletion still uses, and adds an Albanian status.title translation whose placeholder and meaning do not match the local Post Details message. No strings were copied.
- R321, #41616: RSpec Rails is a Mastodon Ruby test dependency; local BE tests use ExUnit.
- R322, #41619: upstream Sass 1.108.1 is already superseded by local FE Sass 1.108.2.
- R323, #41620 and R324, #41623: the Ruby AWS SDK updates do not transfer to local BE ExAws and ExAwsS3 dependencies.

No source change was indicated. No build or deployment was needed; the latest live FE remains the verified R301-R306 artifact on social-b and social-a.

Counts after R324: Mastodon 534 total / 328 reviewed / 19 implemented / 206 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 726 / 81 / 1,375. The Mastodon 382-row and Pleroma twelve-row receipt joins remain unresolved, so remaining counts are matrix arithmetic, not verified queues. Non-ActivityPub Discourse remains excluded.

## R325-R330 Mastodon interaction icons, timeline controls, and compose hints, 2026-11-29

Full SHA, PR, URL, and subject searches found no prior receipt for these six entries. Detailed patches were reviewed for #41625, #41614, and #41606. The Ruby workflow, redesign cleanup, and Rails testing-guide changes were screened against their affected paths and the canonical stack.

- R325, #41625: Mastodon gives the active repost icon a filled center. The local repost action already turns success-green when active and sets aria-pressed; no additional visual state is needed.
- R326, #41624: this updates ruby/setup-ruby pins in Mastodon's composite action and Ruby workflows. The local BE and FE have no matching Ruby setup action.
- R327, #41609: this removes a redesign flag across Mastodon's multi-column frontend. The local FE has neither isRedesignEnabled nor those components.
- R328, #41614: this changes the Mastodon ColumnHeader scroll/unread affordance. The local FE uses a separate floating new-post counter and timeline scroll control.
- R329, #40960: this adds a Rails RSpec command to docs/DEVELOPMENT.md; the local BE uses ExUnit and the FE has a separate JavaScript toolchain.
- R330, #41606: this gates the composer hint on the missing-description preference. The local upload Alt badge already requires the preference and a missing description.

R325-R330 add six Mastodon review dispositions and no implementations. No BE or FE source file was changed. No tests, build, or deployment were run for this batch.

Read-only live check at 2026-11-29 10:46 UTC: social-a and social-b both returned HTTP 200 from /readyz with ready status and two connected peers. Direct A, direct B, and public / responses were 200 and matched. The entry bundle /packs/index-Oo_PEBAf.js returned 200 with raw SHA-256 f392175431c2da41cd8bee294ee2c3735107dd91eca1bfeb66da74071b87fa53 on all three surfaces. /sw.js returned 200 with raw SHA-256 13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44 on all three surfaces. The full canonical artifact uf-upstream-r301-r306-20261129T0906Z-fe remains live on both nodes.

Counts after R330: Mastodon 534 total / 334 reviewed / 19 implemented / 200 remaining; Pleroma 220 / 151 / 43 / 69; overall 2,101 / 732 / 81 / 1,369. Remaining counts are matrix arithmetic while the Mastodon receipt join and the 12-row Pleroma receipt gap remain unresolved. Non-ActivityPub Discourse remains excluded.

## R331-R336 Mastodon commit dispositions and FE rollout, 2026-11-29

Exact SHA, PR, URL, subject, and prior-receipt checks found six new Mastodon commits. None repeats an earlier disposition. One behavior was adapted to the canonical FE; the other five require no local change.

| Review | PR | Commit SHA | Disposition |
| --- | ---: | --- | --- |
| R331 | #41561 | `92aafb8a2458e105492da4a0aac451c057117ee4` | Implemented a per-user preference to hide reply, repost, and like counts in feeds. [Commit](https://github.com/mastodon/mastodon/commit/92aafb8a2458e105492da4a0aac451c057117ee4) |
| R332 | #41601 | `46ca4f3b4a5526a6aed85f5530fc9627dac6e1d2` | No local compose language hint or dismissal flow to adapt. [Commit](https://github.com/mastodon/mastodon/commit/46ca4f3b4a5526a6aed85f5530fc9627dac6e1d2) |
| R333 | #41602 | `bedaf37b18c3cb67b43b12ca922f14f1044fff46` | Mastodon-only Crowdin action digest; no matching local workflow. [Commit](https://github.com/mastodon/mastodon/commit/bedaf37b18c3cb67b43b12ca922f14f1044fff46) |
| R334 | #41532 | `f3966199c0e80a783ac740ce4169bd9194f5b6bb` | Test organization only; no production behavior. [Commit](https://github.com/mastodon/mastodon/commit/f3966199c0e80a783ac740ce4169bd9194f5b6bb) |
| R335 | #41562 | `3d3b32ea6234c2770c8ea6347d44cd4a5487e2f8` | No change; local FE already targets Redux Toolkit `^2.14.0`. [Commit](https://github.com/mastodon/mastodon/commit/3d3b32ea6234c2770c8ea6347d44cd4a5487e2f8) |
| R336 | #41554 | `93db8e6ce00496089f0a04dd9902e6c05337dcbe` | Test-only example consolidation. [Commit](https://github.com/mastodon/mastodon/commit/93db8e6ce00496089f0a04dd9902e6c05337dcbe) |

R334's PR-number substring briefly matched an unrelated Bonfire file hash; the exact Mastodon SHA/PR/URL/subject receipt search found no prior receipt. It is not a duplicate review. The four redundant rereads documented earlier are unchanged, and none of R331-R336 adds another.

### R331 implementation

The FE stores `home.shows.interactionStats` under the existing Pleroma settings store, defaults it to true, and exposes “Show interaction counts in feeds” in home preferences. When disabled, the status action bar omits reply, repost, and like counts. The generic BE preference store already persists this data. No BE runtime code, migration, or service restart was required. The FE changelog and generated English locale were updated. The canonical FE build completed successfully; `git diff --check` passed for the six changed FE files. Tests were not run.

### HA deployment receipt

- Release: `uf-upstream-r331-r336-20261129T1117Z-fe`; archive SHA-256 `47f7ad6e7e34a27d99a6fcb8d47dad3fe0460e862aa1cd74c369d36db3f65628`; manifest SHA-256 `4e8820d38b38dfa514e116fed283742f3ffe3dd21524bc9e722c618e22b41ef1`.
- The `dist` manifest contains 1,987 paths; 1,984 build-owned paths were overlaid after excluding instance configuration. 1,069 files were written (804 new, 265 replacements). The 803 prior paths absent from the new manifest were retained for cached clients.
- The previous R301 manifest omitted `report.html`. The live file on both nodes was the same 2,071,019-byte Vite bundle-visualizer output (`b438b17ea93d59ff6804dd05cd3c2ca4b63d22f4184dd6cf4db2afd344d60ae7`); canonical `vite.config.ts` identifies it as `rollup-plugin-visualizer` output. The deployment baseline therefore added this exact live entry, and both rollback archives preserve it. The new manifest's report hash is `448f75fb4d23eaf24b76f8e4874e9ee0081c0c41374f97fb9962201c448fbc9c`.
- social-b (192.168.250.68) was drained, overlaid, verified, and undrained first. Its scoped rollback archive SHA-256 is `a03f1bdbfc822c77fdabab59b9d451069289b82aead433a6e36bac48760fc6bb`; its 265-entry rollback manifest SHA-256 is `b61b94dc18957d0f6d4aa2d9b88c1bbd6ae92a1d02472c617a9bca1ffbdcac45`.
- social-a (192.168.250.41) followed after social-b was healthy. Its scoped rollback archive SHA-256 is `a8566953f889ade71a66e6b10186b01eb5fdbb3fc04aa13de9f0ac4c0fe49722`; its 265-entry rollback manifest has the same SHA-256 `b61b94dc18957d0f6d4aa2d9b88c1bbd6ae92a1d02472c617a9bca1ffbdcac45`.
- Both nodes and the public site returned HTTP 200 for root and preferences SPA routes, `index.html`, `/packs/index-C300AK7O.js`, `/packs/js/about-BP4yoXQz.js`, `/packs/assets/boot-BhmBJhS_.css`, `/sw.js`, `/manifest.json`, and `/api/v2/instance`. Direct `/readyz` returned ready on both nodes with two connected peers; queue drain status is false on both. The entry bundle, split chunk, CSS, index page, and service-worker hashes match the release manifest on both nodes.
- The post-deployment journal scan found zero matching HTTP 500, ENOENT, static-miss, or controller-error lines (1,357 lines on B, 918 on A). `pleroma.service` was not restarted. Remote extraction and upload staging were removed; the scoped rollback archives are retained.

Counts after R336: Mastodon 534/340/20/194; Pleroma 220/151/43/69; total in scope 2,101/738/82/1,363 (Total/Reviewed/Implemented/Remaining). Mastodon and Pleroma remaining values are arithmetic pending their 382-row and 12-row receipt-join reconciliations. Non-ActivityPub Discourse remains excluded.

## R337-R343 Mastodon report moderation fix and commit review, 2026-11-29

Exact SHA, PR, URL, subject, and prior-receipt checks found seven unique Mastodon commits. All seven were patch-reviewed, with no earlier receipt match. R337 is the only source adaptation; R338-R343 do not add missing local behavior.

| Review | PR | Commit SHA | Disposition |
| --- | ---: | --- | --- |
| R337 | #41346 | 4f38e6674e5190845fe195ce9f8eb07f2ae7109d | Implemented a report-side guard so Deactivate appears only for a local, approved, active account. [Commit](https://github.com/mastodon/mastodon/commit/4f38e6674e5190845fe195ce9f8eb07f2ae7109d) |
| R338 | #41573 | ceb613bfa6601792e264e32723f6a378bef384f2 | Mastodon-specific Like animation; no matching local animation system to transfer. [Commit](https://github.com/mastodon/mastodon/commit/ceb613bfa6601792e264e32723f6a378bef384f2) |
| R339 | #41574 | cbc8cf8007a1dec8a451bc169943eb7369c07380 | Mastodon-specific Boost animation; no useful local behavior change. [Commit](https://github.com/mastodon/mastodon/commit/cbc8cf8007a1dec8a451bc169943eb7369c07380) |
| R340 | #41576 | 66ce127199cef9a257b31895d816fccc0d4cf53f | Animated action counters would add per-row animation to compact localized counts; no transfer. [Commit](https://github.com/mastodon/mastodon/commit/66ce127199cef9a257b31895d816fccc0d4cf53f) |
| R341 | #41571 | 6d0581cbfb112cce0e8e7d6ebe5d6b9de02b27fe | Local NewListForm and its submit handler both prevent default navigation; no reload bug to fix. [Commit](https://github.com/mastodon/mastodon/commit/6d0581cbfb112cce0e8e7d6ebe5d6b9de02b27fe) |
| R342 | #41599 | 799fd83babf1a33be884637ae1555762702fcce1 | Authenticated local users already have the conversation-mute action. [Commit](https://github.com/mastodon/mastodon/commit/799fd83babf1a33be884637ae1555762702fcce1) |
| R343 | #41580 | fad0a3731b3ea9115fa43ca2b031700d08299013 | The spoiler input and autosuggest already ignore Enter during IME composition. [Commit](https://github.com/mastodon/mastodon/commit/fad0a3731b3ea9115fa43ca2b031700d08299013) |

### R337 implementation

The Admin Report API wraps the target account with its local, approved, and disabled state. The FE normalizer previously reduced that wrapper to an account ID and lost the eligibility flags. It now retains those booleans on the normalized report before reducing the account entity. The report menu offers Deactivate only when the target is local, approved, and not disabled. The backend ignores remote account disable requests while still resolving the report, so the guard removes an action that looked available but had no effect. The existing report Delete action remains available.

Changed canonical FE files: src/normalizers/admin-report.ts, src/features/admin/components/report.tsx, and CHANGELOG.md. The BE already returns the required state and needs no runtime source change, setting change, or migration.

### Build and HA deployment receipt

- Canonical FE branch main, HEAD 60052f1d879bf81b0bfa2948a50da672d7a8ffb7; the working tree remained dirty. The Node 26.12.1 and Yarn 4.18.1 immutable install passed with peer dependency warnings. Vite 8.3.8 production build passed. git diff --check passed on the changed FE files; tests were not run.
- Release uf-upstream-r337-r343-20261129T1249Z-fe; archive SHA-256 d2a1e0742d8369b1f133345fbdbc16036ad3ed30d5bfbe2f269c33a1ad2b113b; manifest SHA-256 48baac51635977924687ba01091e516d98a5eee3f5fb2d096a65d24e1b90a5f0. The manifest contains 1,987 paths, 1,984 build-owned paths, and 42,562,626 dist bytes. Entry /packs/index-DDtOxD6d.js SHA-256 2925384d94e9df0bce8c86edae56546d41bfd60f0a79012b415e77aa9ba7e622; sw.js SHA-256 13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44.
- The same artifact was overlaid on social-b first, then social-a. Each node verified 1,984 build-owned paths and wrote 886 files (801 new and 85 replacements), retaining 801 prior content-hashed paths. The scoped rollback contains 85 files per node; no full static tree was copied and no instance-owned files were replaced.
- social-b rollback archive SHA-256 80759c2bcee24c8374538e701cd1733ea6e0aa91956e5a1e41fae09d6efee3ae, 262,458 bytes. social-a rollback archive SHA-256 5a8d8e2ddcef7ecd106f4060f4c4ecefc237a3ff3225fd21570f1269bbd523e4, 262,511 bytes. Both rollback manifests have 85 rows and SHA-256 beb7522e216764fbd4d27fdd2ec6be52d99c3a493940b1ed210d641205b8709a.
- Direct A, direct B, and public /, /preferences, /index.html, /manifest.json, /sw.js, entry JS, About lazy chunk, boot CSS, and /api/v2/instance returned HTTP 200 with expected content types. The raw /index.html, service worker, entry JS, lazy chunk, and CSS hashes matched the manifest on all three surfaces. Root and SPA routes return the expected server-generated HTML wrapper and reference the new entry bundle.
- Both /readyz endpoints returned ready with two connected nodes and drain status ok; public /healthz returned alive. The post-install journal scan found zero HTTP 500, missing-file, static-miss, or controller-error matches: 1,612 B lines since 13:01:33 UTC and 326 A lines since 13:09:01 UTC. Pleroma was not restarted and no BE migration ran. Remote upload and extraction staging were removed; both scoped rollback archives remain.

Counts after R343 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 347 / 21 / 187; Pleroma 220 / 151 / 43 / 69; total 2,101 / 745 / 83 / 1,356. The historical Mastodon and Pleroma receipt joins remain unresolved, so remaining values are arithmetic, not verified unique queues. Non-ActivityPub Discourse is excluded.

## R344-R346 Mastodon patch review, 2026-11-29

Exact SHA, PR, URL, subject, and prior-receipt checks found three unique commits. All three were patch-reviewed. None maps to missing local behavior, so there is no source adaptation.

| Review | PR | Commit SHA | Disposition |
| --- | ---: | --- | --- |
| R344 | #41377 | ec6ae08fb43305036ce0ad62385a9418887b48c2 | Mastodon multi-column border and theme-token styling has no equivalent persistent column frame in the local FE. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/ec6ae08fb43305036ce0ad62385a9418887b48c2) |
| R345 | #41378 | 25cabeb3553c848a1500464342163a6a7efb8023 | The local LoadGap is a border-0 button and has no thick top or bottom separator to reduce. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/25cabeb3553c848a1500464342163a6a7efb8023) |
| R346 | #41379 | 927a305a45d0c71a0357db0b379bf0652028fc72 | Mastodon relocates its content-warning blur state onto the gallery wrapper. The local status uses a separate SensitiveContentOverlay and its gallery owns image sizing; no matching defect was found. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/927a305a45d0c71a0357db0b379bf0652028fc72) |

No source file changed. No build, tests, or deployment were needed for this batch. The exact receipt check found no previous review of these SHAs or PRs. Earlier substring matches for 41379 were unrelated hashes, not receipts.

Counts after R346 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 350 / 21 / 184; Pleroma 220 / 151 / 43 / 69; total 2,101 / 748 / 83 / 1,353. Mastodon and Pleroma remaining values are arithmetic pending their source-window receipt joins. Non-ActivityPub Discourse remains excluded.

## R347-R355 Mastodon review and FE rollout, 2026-11-29

Exact SHA, PR, URL, subject, and prior-receipt checks found nine unique Mastodon commits. All nine received patch-level review. R350 is the only source adaptation; the other eight have no matching behavior gap.

| Review | PR | Commit SHA | Disposition |
| --- | ---: | --- | --- |
| R347 | #41547 | 15e62a41b870dad385e0283e6beaf61f101d13ce | Test-only request and system spec conversion for admin instances; no runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/15e62a41b870dad385e0283e6beaf61f101d13ce) |
| R348 | #41548 | cb514f2501ba6743c7823d5b78635509290942b9 | Test-only admin accounts system spec conversion; no runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/cb514f2501ba6743c7823d5b78635509290942b9) |
| R349 | #41549 | aade045b0be3b178e2afda9d1d125132f1e5d76d | Test-only request and system spec conversion for admin statuses; no runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/aade045b0be3b178e2afda9d1d125132f1e5d76d) |
| R350 | #41598 | 5ffb3a5f91c96af233c9203538d8a9f1fe66acf5 | Implemented a modal history guard in the canonical FE. [Commit](https://github.com/mastodon/mastodon/commit/5ffb3a5f91c96af233c9203538d8a9f1fe66acf5) |
| R351 | #41587 | b672a9478bb97160763ccfe15b94d2a3b831a7f5 | No transfer: local suggestions use a Lexical selection anchor, not Mastodon's hidden textarea mirror. [Commit](https://github.com/mastodon/mastodon/commit/b672a9478bb97160763ccfe15b94d2a3b831a7f5) |
| R352 | #41553 | 799bffa1ed00ecea06c2c7eb9635acd13964238d | Test-only TranslateStatusService spec refactor; no runtime change. [Commit](https://github.com/mastodon/mastodon/commit/799bffa1ed00ecea06c2c7eb9635acd13964238d) |
| R353 | #41556 | aedf9f422c5d1781ace5047fff8ef947b82d57e3 | Test-only spec setup consolidation; no runtime change. [Commit](https://github.com/mastodon/mastodon/commit/aedf9f422c5d1781ace5047fff8ef947b82d57e3) |
| R354 | #41557 | b7ef1070f4ea786574ebe1e8a6930685ca019587 | Test-only policy example consolidation; no runtime change. [Commit](https://github.com/mastodon/mastodon/commit/b7ef1070f4ea786574ebe1e8a6930685ca019587) |
| R355 | #41578 | b943d7e8a83864d94028cd887fc4fbe35bb4fefa | No transfer: the local rollup-plugin-visualizer is already 7.1.3, newer than upstream 7.1.2. [Commit](https://github.com/mastodon/mastodon/commit/b943d7e8a83864d94028cd887fc4fbe35bb4fefa) |

### R350 adaptation

The local modal root already records a soapboxModalKey for each modal history entry. Its POP handler previously closed the current modal without checking the destination key. It now closes only when the destination is a different modal history entry, preventing a same-entry back event from closing the active overlay. The change preserves the local Redux modal stack and adapts the upstream behavior to this FE.

Changed canonical FE files: src/components/modal-root.tsx and CHANGELOG.md. No backend runtime code or migration was needed.

### Build and HA deployment receipt

The canonical FE production build passed with Node 24.16.0, Yarn 4.18.1, and Vite 8.3.8. Vite built 3,410 modules and the service worker built 236. git diff --check passed for the changed FE files; tests were not run.

The packaged canonical dist contains 1,987 paths, 1,984 build-owned paths, and 42,562,773 bytes. Package ID: uf-upstream-r347-r355-20261129T1354Z-fe. Archive SHA-256: e47a8d0791e85760ebd9692a1964feb0db7d7e7d8bcc8d4e93bcd98b902346ff. Manifest SHA-256: f4fcdbf362405b903e7870e9083e50985daa65105a69ab3d585d3739cb51fa41.

The successful runtime release is uf-upstream-r347-r355-20261129T1354Z-fe-r2. The same artifact was installed on social-b first, then social-a. All 1,984 build-owned paths were verified on each node. A wrote 885 files, including 801 new paths; B wrote 84 replacements because the same immutable assets were left by an earlier rolled-back attempt. Prior content-hashed assets were retained.

Two earlier B attempts failed in the deploy verifier and were rolled back by the scoped helper before A was touched. Both rollbacks passed and their archives remain. The corrected r2 deployment then passed direct verification on B and A. Final rollback archives remain at both nodes: B SHA-256 7f9cf6062dcc74df0a21a565d4a07301ce79314736c13da0490282a6a32f7fff and A SHA-256 88f4399a471e408e800a6ffe415836e52d85d8dee9166193c27d3889d287ce3a; each contains 84 replaced files.

Direct A, direct B, and public routes returned HTTP 200 for the root and preferences SPA pages, index.html, manifest.json, sw.js, the entry JS, About lazy chunk, boot CSS, and /api/v2/instance. The index, service worker, entry bundle, About chunk, and CSS hashes matched the release manifest on all three surfaces. manifest.json is generated by the running service, so it was checked for HTTP 200, JSON content type, and valid JSON rather than a dist-manifest hash.

Both readiness endpoints returned ready with two connected nodes, both queues were undrained, and pleroma.service remained active. Public /healthz returned alive. Journal scans from 14:24:35 UTC on A and 14:22:40 UTC on B found zero matching HTTP 500, ENOENT, static-miss, or controller-error lines (153 lines on A and 269 on B). No BE restart or migration ran.

Counts after R355 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 359 / 22 / 175; Pleroma 220 / 151 / 43 / 69; total 2,101 / 757 / 84 / 1,344. Remaining values are matrix arithmetic, not verified unique queues, until the Mastodon 382-row and Pleroma 12-row receipt joins are reconciled. Non-ActivityPub Discourse remains excluded.

## R356-R359 Mastodon review, 2026-11-29

Exact SHA, PR, URL, subject, and prior-receipt checks found four unique Mastodon commits. All four received a local applicability comparison. None adds behavior missing from the canonical BE or FE.

| Review | PR | Commit SHA | Disposition |
| --- | ---: | --- | --- |
| R356 | #41545 | 238dea481e8489d4da7e33361ab2110925a88cbe | Mastodon button-file renames and imports reflect its component reorganization; no behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/238dea481e8489d4da7e33361ab2110925a88cbe) |
| R357 | #41546 | d1929f6e9c8f16c92456eae513fc172a80ebda6e | The local account row places the dismiss IconButton inline in its aligned row; no equivalent positioning defect was found. [Commit](https://github.com/mastodon/mastodon/commit/d1929f6e9c8f16c92456eae513fc172a80ebda6e) |
| R358 | #41544 | 6c70a37c9df8a8340d6a947c9ca9317a826af74f | Local mobile navigation is a persistent tab bar, no bottom-sheet component exists, and compose modals already use the R350 history guard. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/6c70a37c9df8a8340d6a947c9ca9317a826af74f) |
| R359 | #41505 | 0fef9ca73fd0344f33261c84b3a20552e220b361 | The BE SchemaOrg provider already emits schema.org JSON-LD for public profiles. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/0fef9ca73fd0344f33261c84b3a20552e220b361) |

No source files changed in this batch. No build or deployment was needed.

Counts after R359 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 363 / 22 / 171; Pleroma 220 / 151 / 43 / 69; total 2,101 / 761 / 84 / 1,340. Remaining values are matrix arithmetic pending the Mastodon 382-row and Pleroma 12-row receipt joins. Non-ActivityPub Discourse remains excluded.

## R360-R363 Mastodon review and frontend release, 2026-11-29

Four new commits passed a prior-receipt check using full SHA and PR number. R360 transferred two useful locale corrections; the other three do not fit this codebase.

| Review | PR | Commit | Finding |
| --- | ---: | --- | --- |
| R360 | #41569 | a80c28453824b20baa363e838d154a9096b5a0bf | Adopted the Persian mute-duration translation and Russian ICU plural form for grouped notifications. Other locale wording in the patch did not justify a local change. [Commit](https://github.com/mastodon/mastodon/commit/a80c28453824b20baa363e838d154a9096b5a0bf) |
| R361 | #41563 | 0090daaff6f32a8a812d9025803f8faddcbe56f7 | Removes a reference to Mastodon's deleted mock service worker. No corresponding config or mock exists in the canonical FE. [Commit](https://github.com/mastodon/mastodon/commit/0090daaff6f32a8a812d9025803f8faddcbe56f7) |
| R362 | #41572 | 2d3ba7c1637be5ab94ec6169b56e6bf78e01d76d | Ruby OpenTelemetry dependency update; the canonical BE is Elixir/Mix and has no equivalent dependency. [Commit](https://github.com/mastodon/mastodon/commit/2d3ba7c1637be5ab94ec6169b56e6bf78e01d76d) |
| R363 | #41577 | e924afac079b70836da8e853a21dd2bdf24433dc | GitHub CodeQL action digest update; the canonical BE and FE have no matching CodeQL workflow. [Commit](https://github.com/mastodon/mastodon/commit/e924afac079b70836da8e853a21dd2bdf24433dc) |

Canonical FE files changed: src/locales/fa.json, src/locales/ru.json, and CHANGELOG.md. git diff --check, production build, and i18n:check passed. No BE runtime code, dependency, migration, or settings changed; no BE restart was needed.

### Duplicate-screen correction

During candidate selection, Mastodon #41633 (c854ce9b1922db88820d6dae7616f4013090ab92) was reopened from its upstream patch before its prior PR-only R295 receipt was found. It was not counted again and caused no source edit, build, or deployment. The first screen matched SHA/URL but did not match PR-only receipts. Candidate screening now requires exact PR number and full SHA checks across the audit and delta before patch retrieval.

### Build and HA deployment receipt

Artifact and runtime release ID: uf-upstream-r360-r363-20261129T1508Z-fe. The single canonical FE build contains 1,987 paths, of which 1,984 are build-owned. Dist size: 42,562,949 bytes. Manifest SHA-256: 6891705309725522b55ec11afeac87a6543619cf8e537e64ee21489b36b9fb7b. Archive SHA-256: 58ea93b6150ed58e9d6a723cf852505dae85c465c3e02f957ae9282e5df77ea8.

The same artifact was installed on social-b first and then social-a. Each node verified all 1,984 build-owned paths and wrote 890 files (805 new paths and 85 replacements). Existing content-hashed assets were retained. Both nodes were undrained and ready with two connected nodes after deployment; no BE restart or migration ran.

Scoped rollback archives contain 85 prior files each. social-b SHA-256: 0c5f9a23faf8566b330d2a2e3646072089a7eaa4d0342aa3bbf037a014e6c8ed, created 2026-11-29T15:20:10Z. social-a SHA-256: e5b03f8abee9bdccdeb1d087ba4bbe1912f0a31b6968c41e14c64bfaf5f2936c, created 2026-11-29T15:23:26Z. Both rollback manifests have SHA-256 ff79d9c0dc9dc1fb6e1ee1e5b0b9f1237ab7239734ab09f11dca7c4f1d2e5d0f.

Direct social-a and social-b checks and public route checks passed for root, preferences, index, manifest, service worker, entry bundle, About lazy chunk, boot CSS, /api/v2/instance, and /healthz. The public index, service worker, entry bundle, About chunk, and boot CSS hashes matched the release manifest. Readiness was true on both nodes with two connected nodes. Journal scans after deployment found no matching HTTP 500, ENOENT, static miss, or controller error lines on either node. Remote staging and upload directories were removed; rollback archives remain available.

Counts after R363 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 367 / 23 / 167; total 2,101 / 765 / 85 / 1,336. Remaining counts are arithmetic, not verified unique queues, until the Mastodon 382-row and Pleroma 12-row receipt joins are reconciled. Non-ActivityPub Discourse remains excluded.
## R364-R370 Mastodon dependency and workflow review, 2026-11-29

Seven unique commits passed exact SHA and PR receipt screening and were compared with the canonical FE and BE. None adds a missing local dependency or workflow.

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R364 | #41581 | bf430a448dc49c390a61ca215b12922126342462 | No transfer: the canonical FE has no @vitejs/plugin-legacy dependency. [Commit](https://github.com/mastodon/mastodon/commit/bf430a448dc49c390a61ca215b12922126342462) |
| R365 | #41582 | 6c777f501793a0156dc810d00d3edf474deb5e54 | No transfer: local Vite is 8.3.8, newer than the upstream 8.3.6 target. [Commit](https://github.com/mastodon/mastodon/commit/6c777f501793a0156dc810d00d3edf474deb5e54) |
| R366 | #41585 | 13a818b7eac200545d350331d0e0eae91111ec3e | No transfer: the three changed Crowdin workflows do not exist in the canonical BE or FE. [Commit](https://github.com/mastodon/mastodon/commit/13a818b7eac200545d350331d0e0eae91111ec3e) |
| R367 | #41586 | ab92a7602f54101c77de48764376ca5fdb54cd67 | No transfer: neither canonical repo has the Docker image publishing workflow changed by this digest update. [Commit](https://github.com/mastodon/mastodon/commit/ab92a7602f54101c77de48764376ca5fdb54cd67) |
| R368 | #41593 | 4460dd358a200aed28cb7cede3bc227e42cfbdcb | No transfer: the patch updates jsdom inside Mastodon's separate streaming workspace. The local FE owns its test-only jsdom dependency; the related streaming update was also assessed in R178. [Commit](https://github.com/mastodon/mastodon/commit/4460dd358a200aed28cb7cede3bc227e42cfbdcb) |
| R369 | #41595 | 66346faa23e1461c46eab0e9e4bca0e5146441bb | No transfer: the pinned Elasticsearch devcontainer service has no local counterpart. [Commit](https://github.com/mastodon/mastodon/commit/66346faa23e1461c46eab0e9e4bca0e5146441bb) |
| R370 | #41596 | 9e402abdc09a63df30d2ac68fcb80fe801de8706 | No transfer: canonical FE Sass is 1.108.2, newer than upstream 1.108.0. [Commit](https://github.com/mastodon/mastodon/commit/9e402abdc09a63df30d2ac68fcb80fe801de8706) |

No source, changelog, build, test, or deployment change was needed.

Counts after R370 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 374 / 23 / 160; total 2,101 / 772 / 85 / 1,329. Mastodon and Pleroma remaining values are arithmetic while their receipt joins remain unresolved. Non-ActivityPub Discourse remains excluded.
## R371-R378 Mastodon cleanup and behavior review, 2026-11-29

Eight new commits passed receipt screening. Four were patch-reviewed and four were screened from test-only or nonmatching dependency targets. None applies to the canonical source.

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R371 | #41559 | 4dff13d48694e302d1a161b3d0795284a512b482 | No transfer: removes a Tor and Privoxy example from Mastodon's Docker Compose setup; no matching service or priv-config exists here. [Commit](https://github.com/mastodon/mastodon/commit/4dff13d48694e302d1a161b3d0795284a512b482) |
| R372 | #41555 | f9a2646e4a16af6fdbe693455476e4108eb187e0 | No transfer: the Rails page edits notification-email settings, while the local mailer token endpoint only handles digest unsubscribe and uses User.switch_email_notifications. [Commit](https://github.com/mastodon/mastodon/commit/f9a2646e4a16af6fdbe693455476e4108eb187e0) |
| R373 | #41552 | 4dd3a453750ea8bcb64a87f4323b021548842b9e | Test-only serializer spec example consolidation. No runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/4dd3a453750ea8bcb64a87f4323b021548842b9e) |
| R374 | #41551 | 133c1870f5dab235c9d02ecca4a5eb58be0ce1c9 | No transfer: this is a Mastodon legacy stylesheet cleanup and emoji picker CSS-module move. Local status navigation has explicit propagation guards and its styles use separate components. [Commit](https://github.com/mastodon/mastodon/commit/133c1870f5dab235c9d02ecca4a5eb58be0ce1c9) |
| R375 | #41527 | 1c5fa21a62d7d6120291f7b9a623c6ea0fda24e8 | No transfer: Bundler version applies to Ruby; canonical BE uses Elixir/Mix and FE uses Yarn. [Commit](https://github.com/mastodon/mastodon/commit/1c5fa21a62d7d6120291f7b9a623c6ea0fda24e8) |
| R376 | #41454 | a19ce61c03d7b0b74fc1767e7b431237b14c8d5c | No transfer: canonical FE has no react-immutable-proptypes dependency. [Commit](https://github.com/mastodon/mastodon/commit/a19ce61c03d7b0b74fc1767e7b431237b14c8d5c) |
| R377 | #41530 | 7395f6c25327950f204d4b02bde9e4ebff24e2e9 | Test-only controller spec conversion. No runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/7395f6c25327950f204d4b02bde9e4ebff24e2e9) |
| R378 | #41537 | 75d7e51fbf41c094380195b587f89bc2c68578ba | Test-only request spec fixture and round-trip reduction. No runtime behavior to transfer. [Commit](https://github.com/mastodon/mastodon/commit/75d7e51fbf41c094380195b587f89bc2c68578ba) |

### Pleroma crosswalk screen

Five Pleroma QtFastStart commits dated Nov 10 map through the SHA/PR crosswalk to PR #8065, whose earlier review already rejected enabling the whole-video in-memory parser as a default upload filter. The local parser is used for bounded media-preview processing; the five branch commits were not reopened, fetched, or counted. This relies on the existing PR-level receipt and leaves the unresolved Pleroma row join unchanged.

Counts after R378 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 382 / 23 / 152; total 2,101 / 780 / 85 / 1,321. Remaining Mastodon and Pleroma values remain arithmetic pending their receipt joins. Non-ActivityPub Discourse remains excluded. No source, changelog, build, test, or deployment change was needed.

## R379-R386 Mastodon review and FE rollout, 2026-11-29

Eight new Mastodon commits passed full-SHA and exact-PR receipt screening. No commit in this batch had a prior disposition. R379 is the only change adapted to the canonical source.

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R379 | #41523 | 0229a50954c43e3b634caa512a82386ac2e58303 | Implemented only the mute-duration translation in Spanish, French, Hebrew, Hungarian, and Icelandic. Other Crowdin edits were omitted where local wording differs or the value is already translated. [Commit](https://github.com/mastodon/mastodon/commit/0229a50954c43e3b634caa512a82386ac2e58303) |
| R380 | #41543 | 9ee8e0f9bf57130e742936e6f5f07289626d32b4 | No transfer: this updates the Ruby sanitize gem; the canonical BE is Elixir and uses fast_sanitize. [Commit](https://github.com/mastodon/mastodon/commit/9ee8e0f9bf57130e742936e6f5f07289626d32b4) |
| R381 | #41525 | 1417bfe1359e564b48ecee5b24f56c00ae3ce52c | No transfer: canonical FE uses @vitejs/plugin-react 6.3.0, newer than the upstream 6.2.1 target. [Commit](https://github.com/mastodon/mastodon/commit/1417bfe1359e564b48ecee5b24f56c00ae3ce52c) |
| R382 | #41542 | 5100b3ec44539926e82396017133adb852a01da7 | No transfer: Nokogiri is a Ruby dependency with no matching local dependency. [Commit](https://github.com/mastodon/mastodon/commit/5100b3ec44539926e82396017133adb852a01da7) |
| R383 | #41510 | 4d7bf5615e9573c6b5aa6d607cf2018a0729e170 | No transfer: the import and CI label changes are specific to Mastodon's media container and workflow; no matching local module or job exists. [Commit](https://github.com/mastodon/mastodon/commit/4d7bf5615e9573c6b5aa6d607cf2018a0729e170) |
| R384 | #41535 | 49710686280e61fde852ff08fe045ecdd747638b | No direct transfer: this consolidates Mastodon's status-rendering tree. The canonical FE has separate status components and cross-protocol normalization, so replacing the upstream hierarchy is not a safe patch. [Commit](https://github.com/mastodon/mastodon/commit/49710686280e61fde852ff08fe045ecdd747638b) |
| R385 | #41533 | ba082cb8664873b26218bc240371b3c7cdf96c82 | No transfer: the changes target Mastodon's CSS-module field wrappers; the local FormGroup and Tailwind inputs have no equivalent defect identified. [Commit](https://github.com/mastodon/mastodon/commit/ba082cb8664873b26218bc240371b3c7cdf96c82) |
| R386 | #41528 | 38d6fac7505fc32f5c7878dcbaa2f3af92a18c9b | No transfer: the removed Playwright type shim does not exist in the canonical FE. [Commit](https://github.com/mastodon/mastodon/commit/38d6fac7505fc32f5c7878dcbaa2f3af92a18c9b) |

### Canonical FE adaptation and deployment

R379 changed only mute_modal.duration. Its English message remains Duration, while the five local translations were still English fallbacks. The FE changelog records the localization. Other upstream translation changes were not copied because this FE uses different terms for likes and hidden domains, or already has a suitable translation.

The FE immutable install and production build passed with Node 24.16.0, Yarn 4.18.1, and Vite 8.3.8. The existing ESLint peer-dependency warning remains. i18n:check passed and left en.json and build/messages.json byte-identical. Scoped git diff --check passed. Tests were not run.

Release: uf-upstream-r379-r386-20261129T1615Z-fe. The single artifact has 1,987 paths, 1,984 build-owned paths, 42,562,959 bytes in dist, and archive SHA-256 06118b5400bbfc764ed4ced034b53432691a2bc70087db07629e98fe691550b6. Manifest SHA-256: c664d296d85fb7b20f274847985abe6b2de9cacd8f14a08374ee9da3983a8aa0.

The same artifact was installed social-b first, then social-a. Each node verified all 1,984 build-owned paths and wrote 899 paths: 811 new assets and 88 replacements. The 811 prior content-hashed paths were retained. Both nodes ended ready, undrained, and connected to two nodes. Direct root, preferences, manifest, service worker, entry bundle, About chunk, boot CSS, and instance API checks passed. Public route and asset-hash checks passed. Journal scans found zero matching errors and zero error-priority entries: B had 210 service lines since 2026-11-29T16:25:19Z; A had 134 since 2026-11-29T16:27:52Z. The exploratory scan from 16:15Z also included an outbound federation fetch warning with remote HTTP 500 at 16:16:57Z, before the rollout, and a false match on a timestamp fraction.

Scoped 88-file rollback archives remain on both nodes. Social-b archive SHA-256: 754ecd94271e7e80c5a35b6ac7d99230ebf7ee712f86faffc35f2f0b6bb1cfaf. Social-a archive SHA-256: 3aca9d0cddfe4a98fb3f7f8a4d8be99f245a4796a117eb74d8c94cb8dc0b5f51. Both rollback manifests have SHA-256 54b1154542ee60e90086c684072c937c94d369edf76b255fafa96f3d5273f38a. Remote upload and extraction staging were removed. No BE runtime source, backend restart, or migration changed. Full receipt: .codex-deploy/uf-upstream-r379-r386-20261129T1615Z-fe/release-receipt.json.

Counts after R386 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 390 / 24 / 144; total in scope 2,101 / 788 / 86 / 1,313. Remaining Mastodon and Pleroma values are arithmetic pending the 382-row Mastodon and 12-row Pleroma receipt joins. Non-ActivityPub Discourse remains excluded.

## R387-R394 Mastodon commit review and usefulness matrix, 2026-11-29

Eight new Mastodon commits passed exact full-SHA and PR receipt checks. Six received targeted patch review; two were screened by changed paths and subject. No earlier disposition matched, and no duplicate was added. None exposed a missing local behavior worth changing in this batch.

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R387 | #41515 | 47140d4d0dffedcf53aa89286150aa52825fede1 | No transfer: Mastodon's status header and quote layout differs from the local multi-protocol status components. Local author names already use bidirectional isolation and truncation. [Commit](https://github.com/mastodon/mastodon/commit/47140d4d0dffedcf53aa89286150aa52825fede1) |
| R388 | #41529 | bb9667aa1fb85e137a0101e71568d6f976a42322 | No transfer: the local verified profile field uses its own success color and check treatment; no matching styling defect was found. [Commit](https://github.com/mastodon/mastodon/commit/bb9667aa1fb85e137a0101e71568d6f976a42322) |
| R389 | #41524 | 4b14f8023d3800674cbffe23208603a811ab6598 | No transfer: the local composer already treats prefilled text as content and does not reject it by comparing it with initialText. [Commit](https://github.com/mastodon/mastodon/commit/4b14f8023d3800674cbffe23208603a811ab6598) |
| R390 | #41526 | 9f05c9b38b096c0ba8c9d4d78b13ea500fa23863 | No transfer: this migrates Mastodon from its legacy Button API across many components; canonical FE has a separate themed button and Tailwind control system with no matching legacy component. [Commit](https://github.com/mastodon/mastodon/commit/9f05c9b38b096c0ba8c9d4d78b13ea500fa23863) |
| R391 | #41519 | a297b9e93fed2b7786773ba82a122a9b520bf849 | No transfer: this removes Vagrant-specific project support; no Vagrant paths exist in canonical BE or FE. [Commit](https://github.com/mastodon/mastodon/commit/a297b9e93fed2b7786773ba82a122a9b520bf849) |
| R392 | #41496 | da4edd9b8003f54a5815165b5c8193604fbe679d | No transfer in this batch: this adds persistent custom crawler rules and changes robots policy. Local robots.txt is generated from the deployment indexable setting; applying new crawler policy needs a product decision. [Commit](https://github.com/mastodon/mastodon/commit/da4edd9b8003f54a5815165b5c8193604fbe679d) |
| R393 | #41516 | ca2f092f4f580b1993bae3ac4f4742b748f18ad1 | No transfer: local status videos already render inside rounded media containers. [Commit](https://github.com/mastodon/mastodon/commit/ca2f092f4f580b1993bae3ac4f4742b748f18ad1) |
| R394 | #41513 | 08b05423b5e1f8c6c57a10d49760fd0ecd8846f4 | No transfer: the upstream beta-version metadata change has no portable runtime behavior. [Commit](https://github.com/mastodon/mastodon/commit/08b05423b5e1f8c6c57a10d49760fd0ecd8846f4) |

No canonical BE or FE source, changelog, build artifact, or deployment changed for this batch. The existing FE release remains on social-b and social-a; no new rollout was needed.

## Current-head receipt reconciliation, 2026-11-29

The official Mastodon `main` and Pleroma `develop` refs were rechecked at `b883ea22f980049fbcde03bd4e4e82a7bc22470f` and `aea24a97c41525780e3911ea219b7d2851f5062f`. Mastodon has 136 commits in the saved interval from `9bd703117f9945f9a3ac657ba045e2549898bfcc` (#41794) through `b883ea22f980049fbcde03bd4e4e82a7bc22470f` (#41954). All 136 already have exact-SHA dispositions: 55 rows in the 2026-11-29 delta TSV and 81 prior commit-level receipts in the audit and matrix. The head commit #41954 is R265, with the disposition `No local CodeQL workflow.`

The earlier 21-item candidate list marked as lacking receipts was incorrect. Those commits already have specific dispositions in the older audit and matrix sections. The mismatch came from checking the current delta TSV without joining those earlier receipts. No patch was reopened or reread during this reconciliation, and none of the 136 commits is counted again.

Pleroma has three commits in the saved interval from `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6` through `aea24a97c41525780e3911ea219b7d2851f5062f`; they already have R266-R268 receipts. There is no new commit at either official branch tip beyond these recorded dispositions.

No BE or FE source, build, or deployment changed in this reconciliation. Counts remain those recorded after R394: Mastodon 534 total / 398 reviewed / 24 implemented / 136 arithmetic remaining; Pleroma 220 / 151 / 43 / 69. Remaining values are still not verified queue sizes because the pinned source inventory join remains open. Non-ActivityPub Discourse is excluded.

## R395 Mastodon commit screen, 2026-11-29

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R395 | #41514 | 86e04d5b3dea374bfb975e1c0a5eeec372dfac19 | Screened: the commit deletes only the three-line root `.watchmanconfig`. That file is absent from canonical BE and FE. The BE's `Oban.Queues.Watchman` references are unrelated. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/86e04d5b3dea374bfb975e1c0a5eeec372dfac19) |

This was a path-level screen after exact SHA and PR checks; no source patch was needed. No BE or FE source, build, test, or deployment changed.

Counts after R395 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 399 / 24 / 135; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 797 / 86 / 1,304. Remaining Mastodon and Pleroma values remain arithmetic pending the pinned source inventory receipt join. Non-ActivityPub Discourse remains excluded.

## Mastodon R396-R403 patch review, 2026-11-29

| Review | PR | Commit | Disposition |
| --- | ---: | --- | --- |
| R396 | #41512 | 0c812343bbd30f36d9f68548c0b6dfabda4dcd1b | Implemented in canonical FE: Escape clears the current query after autosuggest closes, cancels a pending submission, removes the query token, clears results, and returns focus to the input. [Commit](https://github.com/mastodon/mastodon/commit/0c812343bbd30f36d9f68548c0b6dfabda4dcd1b) |
| R397 | #41511 | a255155a24802ab43d8fec99cab57a0a16411e3d | No transfer: the local account header already confirms with the domain value and dispatches blockDomain(domain); the Mastodon status-hook/modal crash path is absent. [Commit](https://github.com/mastodon/mastodon/commit/a255155a24802ab43d8fec99cab57a0a16411e3d) |
| R398 | #41509 | 641ae8574ce7b3cbc5b17a91a5def94e8b7ded9d | No transfer: the redesigned Mastodon direct-conversation rows use a different data flow; local rows open the latest status and mark the conversation read. [Commit](https://github.com/mastodon/mastodon/commit/641ae8574ce7b3cbc5b17a91a5def94e8b7ded9d) |
| R399 | #41500 | c359e234b0fcc34276c3f7de56461f1459520a87 | No transfer: the changed and added locale keys do not exist in canonical FE source/locales; the Nan-TW locale and Rails Polish translations are not part of this build. [Commit](https://github.com/mastodon/mastodon/commit/c359e234b0fcc34276c3f7de56461f1459520a87) |
| R400 | #41479 | 4011995cfe97448e5551fb3366d5559984bc2490 | Implemented in canonical FE: vertical Mongolian post markup now allows horizontal scrolling for long content. [Commit](https://github.com/mastodon/mastodon/commit/4011995cfe97448e5551fb3366d5559984bc2490) |
| R401 | #41503 | 60ab3f0c271bba585d12e9c3867f05df8b131095 | No transfer: the change configures Rails Devise HTML form responses; the Elixir API already returns 422 for validation errors. [Commit](https://github.com/mastodon/mastodon/commit/60ab3f0c271bba585d12e9c3867f05df8b131095) |
| R402 | #41501 | f19bafbb0a16dd0f0ce6d9e85e6933660eeb8edc | No transfer: the broad Mastodon redesign-button migration has no corresponding legacy API in the local Tailwind component system. [Commit](https://github.com/mastodon/mastodon/commit/f19bafbb0a16dd0f0ce6d9e85e6933660eeb8edc) |
| R403 | #41483 | cf2fa84adae3d1d5236ff8620f71ad0bce300168 | No transfer: the server-rendered Mastodon sign-up styles do not match a local component or stylesheet. [Commit](https://github.com/mastodon/mastodon/commit/cf2fa84adae3d1d5236ff8620f71ad0bce300168) |

Canonical FE source now includes the R396 and R400 adaptations, with user-facing notes in CHANGELOG.md. A single full-tree production artifact and social-a/social-b rollout are pending. No BE source changed. No unit tests were run.
Counts after R403 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 407 / 26 / 127; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 805 / 88 / 1,296. Remaining Mastodon and Pleroma values are arithmetic pending the pinned source-inventory receipt join. Non-ActivityPub Discourse remains excluded.
## R396 and R400 FE rollout closure, 2026-11-29

The full canonical FE artifact uf-upstream-r396-r403-20261129T1807Z-fe was built once and deployed social-b first, then social-a. This closes the pending rollout note in the R396-R403 review above.

- Type check, targeted ESLint, targeted Stylelint, changed-file diff check, and production build passed. The initial type check found a local helper shadowing the existing clearSearch action; the helper was renamed and the rerun passed. Unit tests were not run.
- The artifact contains 1,987 manifest paths, including 1,984 build-owned paths. Its archive SHA-256 is 3ed7de6065e25848d18da8b2adb35c8b82caa8fbbe235868181c479c22c21c8c; manifest SHA-256 is 6ea26a5c47f759af883f41919ea284ec236d33c09662105fcedd2f043548bb44.
- Both nodes verified 1,984 build-owned paths. Each overlay wrote 887 files: 802 new paths and 85 existing replacements. The two 85-file rollback archives are retained; their hashes and the complete route receipt are in the release-receipt.json beside the artifact.
- Both nodes returned ready with two connected nodes, healthy database/media checks, and passed direct route and asset-hash checks. Public SPA routes and the index, service worker, entry bundle, About chunk, and boot CSS matched the artifact manifest.
- Deployment-window journal scans found zero matching HTTP-500/static/controller errors and zero error-priority lines on either node. Temporary upload and private staging directories were removed. No backend restart or migration occurred.

Counts remain after R403 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 407 / 26 / 127; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 805 / 88 / 1,296. Remaining Mastodon and Pleroma values are arithmetic pending the pinned source-inventory receipt join. Non-ActivityPub Discourse remains excluded.

## Mastodon R404-R420 screens and patch reviews, 2026-11-29

Seventeen new Mastodon SHAs passed the corrected exact-SHA/PR receipt join. Thirteen were screened from metadata and local dependency/path checks; four patches were read and compared to the canonical implementation.

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R404 | #41506 | 599d816f6e4dd444766155cbce05ffea8568d2f8 | Screened: Rails dependency update; neither canonical repository has a Gemfile or Rails application. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/599d816f6e4dd444766155cbce05ffea8568d2f8) |
| R405 | #41507 | c1aa5790ea3c3b2cbedf4536e55e35ec76518e2d | Screened: rollup-plugin-gzip is absent from FE package.json and yarn.lock; the local build uses Vite. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/c1aa5790ea3c3b2cbedf4536e55e35ec76518e2d) |
| R406 | #41497 | 872199351dd5e3c6ab068b2e9644bf2ff83351be | Screened: Ruby setup input belongs to a Rails GitHub workflow; the canonical repositories have no .github/workflows or Ruby build. [Commit](https://github.com/mastodon/mastodon/commit/872199351dd5e3c6ab068b2e9644bf2ff83351be) |
| R407 | #41492 | 5941ee41859c2f29285f327d9465de0d3a63f4ae | Screened: shared GitHub workflow YAML has no local counterpart. [Commit](https://github.com/mastodon/mastodon/commit/5941ee41859c2f29285f327d9465de0d3a63f4ae) |
| R408 | #41462 | 4b6cfbbda45cc257fb72a3452d1a1e1056cd9e02 | Screened: no .devcontainer directory or devcontainer Renovate section is present. [Commit](https://github.com/mastodon/mastodon/commit/4b6cfbbda45cc257fb72a3452d1a1e1056cd9e02) |
| R409 | #41473 | 6b4fd16a914896d29d3f9fce799053763cdc52d8 | Screened: ws is absent from the canonical FE manifest and lockfile. [Commit](https://github.com/mastodon/mastodon/commit/6b4fd16a914896d29d3f9fce799053763cdc52d8) |
| R410 | #41480 | 2063f68e93e01333697569735d77e12317241b92 | Screened: Admin::ServerCheck is a Rails fabricator with no matching local model or test subsystem. [Commit](https://github.com/mastodon/mastodon/commit/2063f68e93e01333697569735d77e12317241b92) |
| R411 | #41493 | cab89a7df2d362d0a1efb6bd1ba5c4c84bf8aaaf | Screened: GitHub Actions lint parallelization has no local workflow counterpart. [Commit](https://github.com/mastodon/mastodon/commit/cab89a7df2d362d0a1efb6bd1ba5c4c84bf8aaaf) |
| R412 | #41499 | 9be15245c9a0ecd5085e4750f01b5af6154f8ce3 | Screened: there is no CodeQL GitHub workflow in canonical BE or FE. [Commit](https://github.com/mastodon/mastodon/commit/9be15245c9a0ecd5085e4750f01b5af6154f8ce3) |
| R413 | #41490 | 5787639bfce7bc0cb1ed531881cb1a97739e5098 | Patch-reviewed: Mastodon's floating composer changes state by viewport width and height. Local composing uses the shared fixed, scrollable ModalRoot, so the state model does not map safely. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/5787639bfce7bc0cb1ed531881cb1a97739e5098) |
| R414 | #41489 | cf82613ff7e6840086342df1067f3343f3c66086 | Screened: Mastodon v4.7.5 version metadata has no portable runtime behavior. [Commit](https://github.com/mastodon/mastodon/commit/cf82613ff7e6840086342df1067f3343f3c66086) |
| R415 | #41463 | d0c9564873627a09682bdf77dcfb90d3ba8dcb35 | Screened: Renovate lockfile grouping is project-specific update policy and adds no runtime behavior. [Commit](https://github.com/mastodon/mastodon/commit/d0c9564873627a09682bdf77dcfb90d3ba8dcb35) |
| R416 | #41482 | b39d8f40e766c55a62df9d96dfcf3939890d0c03 | Patch-reviewed: the fix bounds JSON-LD before and after compaction. Local inbound ActivityPub normalization validates decoded maps and does not compact JSON-LD. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/b39d8f40e766c55a62df9d96dfcf3939890d0c03) |
| R417 | #41481 | 27ffd02208d82bd8858376f8a49a2e31eca2e299 | Patch-reviewed: Mastodon changes Rack Forwarded-header priority and strips Forwarded in Nginx. Local RemoteIp parses only configured x-forwarded-for after checking the socket peer against trusted proxies. No transfer. [Commit](https://github.com/mastodon/mastodon/commit/27ffd02208d82bd8858376f8a49a2e31eca2e299) |
| R418 | #41477 | 2718ce481aafad8ba5cd88d1e28120790aa0d42c | Patch-reviewed: Mastodon's banner and theme tokens are absent from the Tailwind FE, so no direct styling edit transfers. [Commit](https://github.com/mastodon/mastodon/commit/2718ce481aafad8ba5cd88d1e28120790aa0d42c) |
| R419 | #41466 | 77a0b36b54162e7395b7d72261af990309ea9fd8 | Screened: Mastodon updates Sass to 1.107.1; canonical FE already uses 1.108.2. [Commit](https://github.com/mastodon/mastodon/commit/77a0b36b54162e7395b7d72261af990309ea9fd8) |
| R420 | #41405 | 40d45f9304921be61e9e33ffc3985a5b1bd74419 | Screened: Rails schema dump change has no matching schema.rb; canonical BE persistence uses Ecto. [Commit](https://github.com/mastodon/mastodon/commit/40d45f9304921be61e9e33ffc3985a5b1bd74419) |

This batch adds 17 Mastodon dispositions, four at patch depth and thirteen screened by dependency, file, or subsystem identity. It adds no implementation. No BE/FE runtime source, test, build, or deployment changed.

## Pleroma ancestry-join correction and duplicate note, 2026-11-29

The initial SHA/subject join marked 82 Pleroma source-inventory rows as no-hit because feature-branch commits do not carry their PR number in the subject. The corrected join helper reads the pinned Pleroma SHA/PR crosswalk and keeps PR references in project context. Its revised receipt file is source-inventory-receipt-join-r1.tsv. Those rows now have PR-hit-check-context status; that status is a prompt to check the referenced disposition, not proof that every row is reviewed. Pleroma's matrix totals therefore do not change and its remaining count stays arithmetic.

One duplicate reread occurred in this continuation: the #8051 patch was fetched before the existing PR review/adaptation was found in this audit. No edit or review credit resulted. There are five known duplicate rereads cumulatively, including the four recorded in the prior audit; #8051 is the fifth. The review was not a reason to count any commit twice.

## Live FE verification, 2026-11-29T19:10:21Z

Read-only direct checks at social-a (192.168.250.41:4000) and social-b (192.168.250.68:4000) returned /readyz HTTP 200 with ready=true, two connected nodes, replicated media ok, database ok, and version 3.9.0+unfathomably-be. On both nodes, /index.html, /sw.js, the entry bundle, the About chunk, and boot CSS returned HTTP 200 and matched the R396-R403 artifact hashes: index 99483a4f20c28eb1be80baf956534629570ed98d17bf58e9f7d0f906c4939ee5; service worker 2388c6594120881bcc320b9b2a5033515abb1339a19579ff1776bba333344fff; entry 0e98eafbd05020543d15b07e5ec006188b742941a23d842470d245a3e6619a2f; About 4bb21f7287eeccd6c0b608faabda2a0623115dec71750fce9b92a27012a88f2c; boot CSS 16c2ab9028931a87e724ac8e5ecba7e9363fcf7aa9ea0783cf051af1507e2fdf. No live state changed.


## Mastodon R421-R425 patch review and FE implementation, 2026-11-29

Five unique Mastodon commits from the pinned inventory had no SHA or project-scoped PR receipt. All five received patch-level review. R421 and R422 exposed directly matching FE gaps and were adapted in canonical FE. R423-R425 had no safe transfer. No earlier disposition was reopened, and this batch added no duplicate review.

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R421 | #41471 | 0c57b0cdd0e3307f914e3324990adc3db07abe74 | Implemented: the old hotkey searched for input#search, while local inputs use generated IDs and the navbar search is hidden below the large-screen breakpoint. The handler now focuses the first visible local Search field or navigates to /explore with one-time focus state. The Explore page consumes that state after focus. [Commit](https://github.com/mastodon/mastodon/commit/0c57b0cdd0e3307f914e3324990adc3db07abe74) |
| R422 | #41452 | a0851537767149e307149990c66bbb44a82f6d59 | Implemented: local Search has the same SVG-inside-clear-button structure. Its icon no longer intercepts pointer input, leaving the button as the tap target. [Commit](https://github.com/mastodon/mastodon/commit/a0851537767149e307149990c66bbb44a82) |
| R423 | #41455 | ddd646cd1fec741f92f3c1016218c49ee760a3c4 | No transfer: the patch spans Mastodon redesign Sass modules and high-contrast mixins that have no direct local counterpart. The local Tailwind controls rely on browser forced-color mapping; this review did not establish a matching failure. [Commit](https://github.com/mastodon/mastodon/commit/ddd646cd1fec741f92f3c1016218c49ee760a3c4) |
| R424 | #41465 | 1745492ae2f747c2a81537f1baf2e659692938bb | No transfer: local BE has no Extractor.extract_urls_with_indices equivalent; its URL/entity parser uses different modules and options. [Commit](https://github.com/mastodon/mastodon/commit/1745492ae2f747c2a81537f1baf2e659692938bb) |
| R425 | #41458 | 048c1f099b4d8e017073f060544cc97ca043053b | No transfer: local invitation usage increments explicitly during registration and is not decremented when a user is deleted, matching the intended behavior. [Commit](https://github.com/mastodon/mastodon/commit/048c1f099b4d8e017073f060544cc97ca043053b) |

Canonical FE changes are in src/features/ui/util/global-hotkeys.tsx, src/features/compose/components/search.tsx, and src/features/explore/index.tsx; CHANGELOG.md records the two visible fixes. Immutable install passed with existing ESLint peer warnings, TypeScript check passed, scoped ESLint passed, and the production build passed. Tests were not run. At review close the FE artifact was prepared for HA; deployment completed afterward and is recorded below.

The official Mastodon main head remains b883ea22f980049fbcde03bd4e4e82a7bc22470f. Official Pleroma Forgejo develop remains aea24a97c41525780e3911ea219b7d2851f5062f. No new branch-tip commits appeared after the saved head check. Pleroma dispositions are unchanged.

Counts after R425 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 429 / 28 / 105; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 827 / 90 / 1,274. Remaining Mastodon and Pleroma values remain arithmetic. Non-ActivityPub Discourse remains excluded.

## R421-R425 FE HA rollout closeout, 2026-11-29

The full canonical FE artifact uf-upstream-r421-r425-20261129T1947Z-fe was deployed to social-b and then social-a. The archive SHA-256 is 95c8b2509f8cc33057b40ca83a3292cec5c457c32e14a07e6a6e6e85e2f44d6b; manifest SHA-256 is 092d589a1c1f6cede598d118339c1e642c1acb14b9b48a23de417fa6bba128cb. Each node verified 1,984 build-owned paths, 801 additions, 88 replacements, and 1,183 existing paths. Direct checks on both nodes matched index, service worker, entry bundle, About chunk, and boot CSS hashes. Public route and asset-hash checks passed. Both nodes finished ready, undrained, and connected to two cluster nodes. Post-deployment journals had zero relevant matches and zero error-priority lines (social-b: 214 service lines; social-a: 141). Upload and temporary staging paths were removed; both 88-file rollback archives remain. No backend restart or migration occurred. See .codex-deploy/uf-upstream-r421-r425-20261129T1947Z-fe/release-receipt.json.


## Mastodon R426 patch review, 2026-11-29

R426 (2676e857b32489688dfaf4ea002e6cd5b1d51bba, merge commit from fork with no numbered PR) changes Mastodon's email sign-in-token flow: it binds the pending attempt to the account revision, rate-limits token attempts, expires and clears the token, and routes failures through authentication handling. The local BE has no email sign-in-token flow. Its different TOTP MFA path uses persisted challenge records with a five-minute expiry, a rate limiter on challenge/verify actions, and account-status checks. No direct transfer is justified by this patch. [Commit](https://github.com/mastodon/mastodon/commit/2676e857b32489688dfaf4ea002e6cd5b1d51bba)

No BE or FE source changed for R426. The reviewed SHA is tracked once in UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv.


## Mastodon R427-R431 metadata and locale review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R427 | #41467 | 640f4675e9f98453abef72ee4127495e4a1d7172 | No transfer: only updates ruby/setup-ruby pins in Mastodon GitHub Actions workflows; neither canonical repo has a matching workflow or Ruby toolchain. [Commit](https://github.com/mastodon/mastodon/commit/640f4675e9f98453abef72ee4127495e4a1d7172) |
| R428 | #41459 | 2b95cbe5299cc16967c029c41d04f61338599388 | No transfer: Mastodon moves @formatjs/intl-pluralrules from 6.3.16 to 6.4.0, while canonical FE uses 7.0.4; this would downgrade the dependency and change its lock graph. [Commit](https://github.com/mastodon/mastodon/commit/2b95cbe5299cc16967c029c41d04f61338599388) |
| R429 | #41468 | 010e34f59b684c2b32b948a9a2866b13a8103bab | No transfer: the automated locale changes cover Mastodon-specific JSON and Rails YAML catalogs. Changed FE keys had no identical English source in canonical FE; the Rails catalog format has no local counterpart. [Commit](https://github.com/mastodon/mastodon/commit/010e34f59b684c2b32b948a9a2866b13a8103bab) |
| R430 | #41461 | 6e8b686ab605f392c59f6351024658c09bfca1b5 | No transfer: removes a Renovate rule for moritzheiber/ruby-jemalloc from Mastodon's .github configuration; canonical repos have no matching Ruby image reference. [Commit](https://github.com/mastodon/mastodon/commit/6e8b686ab605f392c59f6351024658c09bfca1b5) |
| R431 | #41067 | 5ccbf0e488801f9b7ee5fbe9d915f861081fa3ca | No transfer: updates Bundler and Ruby Gemfile.lock dependency versions; canonical BE is Elixir and canonical FE uses Yarn. [Commit](https://github.com/mastodon/mastodon/commit/5ccbf0e488801f9b7ee5fbe9d915f861081fa3ca) |

R427-R431 were screened at patch or file-scope depth. No product source, dependency, locale, or build file changed.


## Mastodon R432-R436 dependency and CI screens, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R432 | #41442 | 30d0c475575f7d0f4332758004f36445bd97491c | No transfer: updates Ruby RuboCop, which has no local toolchain counterpart. [Commit](https://github.com/mastodon/mastodon/commit/30d0c475575f7d0f4332758004f36445bd97491c) |
| R433 | #41444 | 34e53797485d322fc410025a0199b672f6d6f49a | No transfer: pins a Chromaui GitHub Action digest; local repositories do not use this workflow. [Commit](https://github.com/mastodon/mastodon/commit/34e53797485d322fc410025a0199b672f6d6f49a) |
| R434 | #41411 | 5edb3fbb19c06087ac58c309936bcf620c215cee | No transfer: AnnotateRB is a Ruby static annotation gem, absent from the local Elixir and TypeScript dependency graphs. [Commit](https://github.com/mastodon/mastodon/commit/5edb3fbb19c06087ac58c309936bcf620c215cee) |
| R435 | #41419 | 01cd88318c2ef3f3841b9b923c1637e8e66ad1c0 | No transfer: the Axios dependency is not used or locked by canonical FE. [Commit](https://github.com/mastodon/mastodon/commit/01cd88318c2ef3f3841b9b923c1637e8e66ad1c0) |
| R436 | #41430 | e44325a7049116f1ce20a4ce751bdbdef8e9e4cc | No transfer: react-redux 9.3.1 already matches canonical FE's package manifest and lock. [Commit](https://github.com/mastodon/mastodon/commit/e44325a7049116f1ce20a4ce751bdbdef8e9e4cc) |

These five commits had no transferable product behavior or dependency changes.


## Mastodon R437-R441 runtime and Ruby dependency screens, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R437 | #41441 | 1904e8ddd6ea945103f9d9607657a1e378689247 | No transfer: updates the Ruby tzinfo-data gem; local dependency ecosystems differ. [Commit](https://github.com/mastodon/mastodon/commit/1904e8ddd6ea945103f9d9607657a1e378689247) |
| R438 | #41407 | aecbcc643c8287f545ee88b558b2f11cf700e7e2 | No transfer: updates Mastodon's Ubuntu workflow image; canonical repositories use their own GitLab/build and HA runtime environments. [Commit](https://github.com/mastodon/mastodon/commit/aecbcc643c8287f545ee88b558b2f11cf700e7e2) |
| R439 | #41431 | bee18012785cf79edc2a56987dbcdc9d9bdc2f3a | No transfer: changes Mastodon's Node build/runtime pin to 26.13; canonical FE is qualified on Node 24.16 and does not share that workflow. [Commit](https://github.com/mastodon/mastodon/commit/bee18012785cf79edc2a56987dbcdc9d9bdc2f3a) |
| R440 | #41433 | 5f240cd618a52085c3db005c3b9368e7830c3457 | No transfer: Kaminari is a Rails pagination gem; canonical BE does not use Rails. [Commit](https://github.com/mastodon/mastodon/commit/5f240cd618a52085c3db005c3b9368e7830c3457) |
| R441 | #41434 | cd76a3f7c3e56ee3c6eee8be3802ef653e394e95 | No transfer: updates the Ruby csv gem, absent from canonical BE and FE dependency graphs. [Commit](https://github.com/mastodon/mastodon/commit/cd76a3f7c3e56ee3c6eee8be3802ef653e394e95) |

These five dependency/runtime commits have no direct safe transfer.


## Mastodon R442-R446 dependency, translation, and service screens, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R442 | #41439 | 2715032c5b0e482f66b2044cb89b41a4659bb89f | No transfer: updates the Ruby aws-sdk-s3 gem; local BE uses a different dependency ecosystem. [Commit](https://github.com/mastodon/mastodon/commit/2715032c5b0e482f66b2044cb89b41a4659bb89f) |
| R443 | #41440 | 04ab860f0975ffdc6c0ac845beeed2e1a9517776 | No transfer: Mastodon's Sass update is older than canonical FE's resolved 1.108.2. [Commit](https://github.com/mastodon/mastodon/commit/04ab860f0975ffdc6c0ac845beeed2e1a9517776) |
| R444 | #41446 | 90039d2e5680d0506abbda7864b8f024d110a4f6 | No transfer: postcss-preset-env is absent from the canonical FE manifest and lockfile. [Commit](https://github.com/mastodon/mastodon/commit/90039d2e5680d0506abbda7864b8f024d110a4f6) |
| R445 | #41432 | 6759f2ff251d6e809ec0d53a8e798b711885afd6 | No transfer: automated Mastodon locale edits had no changed keys with an identical canonical English source across shared FE locale files; Rails locale outputs do not apply. [Commit](https://github.com/mastodon/mastodon/commit/6759f2ff251d6e809ec0d53a8e798b711885afd6) |
| R446 | #41448 | 7d1d0a89baa77932bfbfcab0db38a61b1609e823 | No transfer: changes Mastodon's LibreTranslate Docker tag; canonical app repos and this deployment workspace contain no matching image config. [Commit](https://github.com/mastodon/mastodon/commit/7d1d0a89baa77932bfbfcab0db38a61b1609e823) |

The Sass, package, and localization changes were compared against canonical FE dependencies and source locales. No product source changed.


## Mastodon R447-R449 Ruby and container-config screens, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R447 | #41450 | b7e0dfbb4d08e3db012888a35168532723176ca2 | No transfer: Rack and Addressable are Ruby web dependencies absent from canonical Elixir/TypeScript repos. [Commit](https://github.com/mastodon/mastodon/commit/b7e0dfbb4d08e3db012888a35168532723176ca2) |
| R448 | #41428 | 19f52d007d3b37185773d0b00d435133e840eee3 | No transfer: uts58 is a Ruby gem/package update, absent from canonical dependency graphs. [Commit](https://github.com/mastodon/mastodon/commit/19f52d007d3b37185773d0b00d435133e840eee3) |
| R449 | #41429 | 0d2b110d87071a411a241aa90749672b62f1e2e3 | No transfer: simplifies Renovate version strings in Mastodon's container-update configuration; canonical repos use different update configuration. [Commit](https://github.com/mastodon/mastodon/commit/0d2b110d87071a411a241aa90749672b62f1e2e3) |

No source implementation transferred.


## Mastodon R450-R455 product review and FE sensitivity fix, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R450 | #41427 | 147bfc1f1784b173a1ce157830c480787dd13fe0 | No transfer: Mastodon's appeals policy and handled-by display have no corresponding local appeals workflow. [Commit](https://github.com/mastodon/mastodon/commit/147bfc1f1784b173a1ce157830c480787dd13fe0) |
| R451 | #41421 | ab76c1ddcaedb09afe69bf7cfc20964c256b1ede | Implemented in canonical FE: content-warning toggles no longer overwrite the separate media sensitivity flag, and editing a status restores its existing sensitivity value. Local warning-removal focus behavior was already present. [Commit](https://github.com/mastodon/mastodon/commit/ab76c1ddcaedb09afe69bf7cfc20964c256b1ede) |
| R452 | #41425 | 72d3038eb82cb286bbddd6dad9ab7c2ec1fc566a | No additional change: the local quoted-status container already prevents media controls from triggering quote navigation and shows media under the quoted status visibility policy. [Commit](https://github.com/mastodon/mastodon/commit/72d3038eb82cb286bbddd6dad9ab7c2ec1fc566a) |
| R453 | #41424 | 3cc07a8a5f7e2e252e29eb20a9d6d29bab3385b0 | No transfer: the local virtual-thread navigation already waits for scroll completion and DOM readiness, cancels when the reader acts, and focuses the selected post after a bounded position correction. [Commit](https://github.com/mastodon/mastodon/commit/3cc07a8a5f7e2e252e29eb20a9d6d29bab3385b0) |
| R454 | #41423 | e8b62b8565408ea488c000112ad5be63d251a0a8 | No transfer: both removed English locale keys are absent from canonical FE source and locale catalogs. [Commit](https://github.com/mastodon/mastodon/commit/e8b62b8565408ea488c000112ad5be63d251a0a8) |
| R455 | #41398 | 267550937a2202c25e61f8f1e918165504043908 | No transfer: both local timeline and detailed-status views already render status media and the quoted status together. [Commit](https://github.com/mastodon/mastodon/commit/267550937a2202c25e61f8f1e918165504043908) |

R451 is the only new source implementation in this batch. Mastodon composition now keeps the content-warning toggle separate from media sensitivity, restores the original sensitive flag when editing a post, and still combines the warning and media flag for publication. Default-sensitive uploads keep their existing behavior. No BE runtime source changed. No commit was rereviewed in this batch.

Counts after R455 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 459 / 29 / 75; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 857 / 91 / 1,244. The full project matrix and implementation yield summary are recorded in UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md. Non-ActivityPub Discourse remains excluded.

## Mastodon R456-R464 autosuggest review and FE rollout, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R456 | #41347 | 7be1842a5292464c3d14b12ff581d7c712e0d5c6 | No transfer: Renovate ARM container version discovery does not match the local image-update configuration. [Commit](https://github.com/mastodon/mastodon/commit/7be1842a5292464c3d14b12ff581d7c712e0d5c6) |
| R457 | #41422 | 87133f5f1f67411b986be75845c3a47fc09edd3a | No transfer: Mastodon runner-image Renovate metadata belongs to a different CI container setup. [Commit](https://github.com/mastodon/mastodon/commit/87133f5f1f67411b986be75845c3a47fc09edd3a) |
| R458 | #41420 | 15a0c98b5dcacbb94bf8e48a51062c8103480b2e | No transfer: removes Mastodon-specific legacy composer selectors; local compose styles follow different components and contracts. [Commit](https://github.com/mastodon/mastodon/commit/15a0c98b5dcacbb94bf8e48a51062c8103480b2e) |
| R459 | #41416 | d24be8364f9b3c2d412d4d5ca3d65ba20d0ccb4a | No transfer: aws-sdk-core is a Ruby dependency with no equivalent in the local Elixir or TypeScript dependency graphs. [Commit](https://github.com/mastodon/mastodon/commit/d24be8364f9b3c2d412d4d5ca3d65ba20d0ccb4a) |
| R460 | #41417 | 3b3c85a22c346ed1ec8b23d2b154a747a0090528 | No transfer: the automated translation refresh changes a different catalog and key set; importing it would overwrite local wording and structure. [Commit](https://github.com/mastodon/mastodon/commit/3b3c85a22c346ed1ec8b23d2b154a747a0090528) |
| R461 | #41418 | bd5c028e063eecb826f89f7f7e8b73a1e92ba987 | No transfer: canonical FE still uses AutosuggestInput, so Mastodon legacy files do not establish that the local component is unused. [Commit](https://github.com/mastodon/mastodon/commit/bd5c028e063eecb826f89f7f7e8b73a1e92ba987) |
| R462 | #41408 | 3bc5c6d019d595f6c359119b6632316cbfdb4e96 | Implemented in canonical FE: when autosuggestions are visible, Shift+Tab dismisses and clears them without consuming the key, so native reverse focus traversal proceeds. The existing input-composition guard is preserved. [Commit](https://github.com/mastodon/mastodon/commit/3bc5c6d019d595f6c359119b6632316cbfdb4e96) |
| R463 | #41403 | 42b9789afa09397b997380a0c74f8b5197a48ac5 | No additional change: local quoted media already opens through the status-media and gallery path. [Commit](https://github.com/mastodon/mastodon/commit/42b9789afa09397b997380a0c74f8b5197a48ac5) |
| R464 | #41370 | b4076a667129c14f6d536700d40379286d3d05c5 | No transfer: UTS58 schemaless-domain extraction and counting do not map to the local Markdown and linkification path. [Commit](https://github.com/mastodon/mastodon/commit/b4076a667129c14f6d536700d40379286d3d05c5) |

R462 is the only new implementation. Canonical FE dismisses and clears open autosuggestions for Shift+Tab, then leaves the key unhandled so the browser moves focus backward. src/components/autosuggest-input.tsx and CHANGELOG.md contain the adaptation. TypeScript check and production build passed; lint and tests were not run. The full FE artifact uf-upstream-r456-r464-20261129T2132Z-fe was deployed social-b, then social-a. Both nodes passed direct readiness and asset checks; public routes and hashes passed. No BE runtime source changed, no BE restart or migration ran. Full artifact and rollback evidence is in the release receipt.

A Pleroma #8021 screening item (c2bdfb6a34756383112618f001f647f0fd3a935c) was accidentally retrieved again before its existing matrix receipt was found. Its adapted change is already recorded and deployed. It receives no new disposition or review credit. This is the sixth acknowledged accidental duplicate reread.

Counts after R464 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 468 / 30 / 66; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 866 / 92 / 1,235. Mastodon and Pleroma remaining counts are arithmetic. Non-ActivityPub Discourse remains excluded.
## Mastodon R465-R470 dependency, tooling, and familiar-follow review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R465 | #41320 | 87b04b498240992bef87c0e67534bf489d3a97e4 | No transfer: updates Ruby Gemfile.lock dependencies for OmniAuth and hashie; canonical BE/FE have no matching Ruby graph. [Commit](https://github.com/mastodon/mastodon/commit/87b04b498240992bef87c0e67534bf489d3a97e4) |
| R466 | #41321 | a20c6bf672c79aa6f5f2f64022d7ba93e18e98e5 | No transfer: removes cross-env from Mastodon build scripts; canonical FE does not use cross-env or these Rails environment variables. [Commit](https://github.com/mastodon/mastodon/commit/a20c6bf672c79aa6f5f2f64022d7ba93e18e98e5) |
| R467 | #41345 | b58654753c1c178ef57442c1632fe2e5d777f7bb | No transfer: pins Mastodon GitHub Actions runners to ubuntu-24.04; canonical repositories use their own CI and deployment workflows. [Commit](https://github.com/mastodon/mastodon/commit/b58654753c1c178ef57442c1632fe2e5d777f7bb) |
| R468 | #41406 | a27f85812a96c464853aae5dd71bc2821148431c | No transfer: local familiar-follower UI already passes only variables used by the rendered message. [Commit](https://github.com/mastodon/mastodon/commit/a27f85812a96c464853aae5dd71bc2821148431c) |
| R469 | #41376 | 8eccbd1e87dc650a927bbca1ad11f84ebb3b8635 | No transfer: updates a Ruby Capybara Playwright test dependency absent from local test toolchains. [Commit](https://github.com/mastodon/mastodon/commit/8eccbd1e87dc650a927bbca1ad11f84ebb3b8635) |
| R470 | #41381 | 154702b1ce75598d81a0bcfe2daa8a171f833702 | No transfer: replaces Mastodon development-only browser timing instrumentation; local FE has no matching helper and BE already uses System.monotonic_time. [Commit](https://github.com/mastodon/mastodon/commit/154702b1ce75598d81a0bcfe2daa8a171f833702) |

Six unique Mastodon commits were reviewed; none required a source change. The current source heads remain Mastodon main b883ea22f980049fbcde03bd4e4e82a7bc22470f and Pleroma develop aea24a97c41525780e3911ea219b7d2851f5062f. The Pleroma inventory contains no no-receipt-hit rows; its PR-context matches are existing grouped receipts and were not reopened. No Pleroma commit was credited in this batch.

Counts after R470 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 474 / 30 / 60; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 872 / 92 / 1,229. Mastodon and Pleroma remaining values are arithmetic. Non-ActivityPub Discourse remains excluded. No source changed, so no build or deployment ran.
## Mastodon R471-R476 security, release, and picker review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R471 | #41400 | 59e92479515cda74c35e4003ab34394bf701e7ab | No transfer: updates Ruby Gemfile.lock entries for bootsnap and msgpack; the local Elixir and TypeScript projects have no matching Ruby dependency graph. [Commit](https://github.com/mastodon/mastodon/commit/59e92479515cda74c35e4003ab34394bf701e7ab) |
| R472 | â€” | a0e2cf9c50d331bd8ab24a51150c37d46bf44cc0 | No code transfer: release/version and Docker image metadata only. Its 4.7.4 notes surface GHSA-288h-6j8h-6x5j; the related identifier-verification behavior is assessed under R474, not counted as a second fix here. [Commit](https://github.com/mastodon/mastodon/commit/a0e2cf9c50d331bd8ab24a51150c37d46bf44cc0) |
| R473 | â€” | 229076af48717b1eac519f34a0a62609ebdb897f | No transfer: local actor fetch binds the fetched ID to the final response origin; named keys require the exact actor controller/owner, and shared-key documents enforce same-origin identities. [Commit](https://github.com/mastodon/mastodon/commit/229076af48717b1eac519f34a0a62609ebdb897f) |
| R474 | â€” | 522173bc982a158e6cbfc14a4abf5bcde4803741 | No transfer: ActivityPub fetches already check the final response origin and decoded object ID before ingestion. A cross-origin canonical migration response is only a hint for a separately contained canonical fetch. [Commit](https://github.com/mastodon/mastodon/commit/522173bc982a158e6cbfc14a4abf5bcde4803741) |
| R475 | #41401 | 092297524e4ce1a42340c7df4116b2a503b647fe | No transfer: the patch restyles Mastodon-specific account-header and notification widgets. Local follow-request screens already use shared authorize/reject controls and the local design system. [Commit](https://github.com/mastodon/mastodon/commit/092297524e4ce1a42340c7df4116b2a503b647fe) |
| R476 | #41390 | b9afeb4c24b3bacafb127535c4f865868bad6bcb | Implemented in canonical FE: use native button activation for the picker. Removing the all-key keydown toggle prevents Tab from opening it and avoids toggling twice on Enter or Space. [Commit](https://github.com/mastodon/mastodon/commit/b9afeb4c24b3bacafb127535c4f865868bad6bcb) |

Six unique commits were reviewed. R476 was adapted in canonical FE; no BE runtime source changed. The local security checks relevant to R473-R474 already bind fetched actor identity and key ownership to the requested/final response origin. The R472 release notes surface GHSA-288h-6j8h-6x5j; its behavior is assessed under R474, so the release metadata is not counted as another implementation.

Counts after R476 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 480 / 31 / 54; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 878 / 93 / 1,223. Remaining counts are arithmetic. Non-ActivityPub Discourse remains excluded. The Mastodon source export has 382 rows and does not join one-to-one with prior receipts; its unmatched row total is not the remaining denominator.

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 31/480 (6.5%). No duplicate commit was credited. Tests were not run. Canonical FE TypeScript check and production build passed; FE HA deployment is recorded separately in this review receipt.
## Mastodon R477-R482 cryptography tests, CI, and tooling review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R477 | #41453 | 462878cadb848bfb0162016790537983dcdc6dd2 | No transfer: enables Mastodon Ruby tests on OpenSSL 3.5 and adjusts a Rails fixture. Canonical BE already supports ML-DSA-44 and gates crypto tests on runtime support; the FE has no corresponding change. [Commit](https://github.com/mastodon/mastodon/commit/462878cadb848bfb0162016790537983dcdc6dd2) |
| R478 | #41832 | f737918b13850b379f96f9639c84bd2733ed3b9b | No transfer: pins the Chromatic action digest in Mastodon GitHub Actions. Canonical FE has no GitHub workflow or Chromatic action to update. [Commit](https://github.com/mastodon/mastodon/commit/f737918b13850b379f96f9639c84bd2733ed3b9b) |
| R479 | #41828 | 13def710c1de423edbc4b7979938ce4d4b7a1a1b | No transfer: updates Ruby Rack and rack-proxy lockfile entries; canonical FE and BE have no Ruby dependency graph. [Commit](https://github.com/mastodon/mastodon/commit/13def710c1de423edbc4b7979938ce4d4b7a1a1b) |
| R480 | #41821 | 4a809e00e5bba9394210d9e6cb3cf18c764c03fd | Implemented in canonical FE tooling: updated Vitest from 5.1.0 to 5.1.1 under the existing 7-day package-age gate. This brings in fresh abort signals for retries and timeout error classes; no production runtime dependency changed. [Commit](https://github.com/mastodon/mastodon/commit/4a809e00e5bba9394210d9e6cb3cf18c764c03fd) |
| R481 | #41823 | 7913777c6f4b6745cf2316e773814b04a556f6bb | No transfer: repairs test setup for a Rails application helper using current_account; neither canonical repository contains that Rails view helper. [Commit](https://github.com/mastodon/mastodon/commit/7913777c6f4b6745cf2316e773814b04a556f6bb) |
| R482 | #41818 | 8280ae41f34f8f6da81dbc2f96d328762aeb72b3 | No transfer: updates the Mastodon Ruby OmniAuth lockfile entry; canonical FE and BE have no Ruby dependency graph. [Commit](https://github.com/mastodon/mastodon/commit/8280ae41f34f8f6da81dbc2f96d328762aeb72b3) |

Six unique Mastodon commits were reviewed. R480 updates the canonical FE test runner from Vitest 5.1.0 to 5.1.1; its production runtime dependencies did not change. R477's ML-DSA test enablement matches existing guarded ML-DSA support and tests in canonical BE. R478-R479 and R481-R482 have no corresponding local action, Ruby dependency, or Rails helper.

Counts after R482 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 486 / 32 / 48; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 884 / 94 / 1,217. Remaining values are arithmetic. Non-ActivityPub Discourse remains excluded. Five commits in this batch are outside the pinned 2026-11-23 source export; their full SHAs were selected from current first-parent history and checked against the canonical audit before patch retrieval.

The existing package-age gate admitted Vitest 5.1.1 and held back newer 5.1.2. FE TypeScript checking passed after the lock update. Tests and production build were not run for this tooling-only change, and no new production deployment was needed. No BE runtime source changed.

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 32/486 (6.6%). No duplicate commit was credited.
## Mastodon R483-R488 dependency, locale, and frontend tooling review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R483 | #41813 | ac35750de03115c4e0f205fc20c695b6807a7f36 | No transfer: updates a Ruby WebMock dependency. Canonical BE and FE do not use the Ruby dependency graph changed by this commit. [Commit](https://github.com/mastodon/mastodon/commit/ac35750de03115c4e0f205fc20c695b6807a7f36) |
| R484 | #41812 | d2cab540b0b5388775b6ad080376edd23633602a | No transfer: updates OpenTelemetry instrumentation for Rack. The canonical backend is Elixir and has no Rack middleware or Ruby package to update. [Commit](https://github.com/mastodon/mastodon/commit/d2cab540b0b5388775b6ad080376edd23633602a) |
| R485 | #41810 | 7f3c5bd217db57a9622df577dcdd94ccc5fd766b | No transfer: updates the Mastodon Ruby lint dependency lock. Canonical FE uses ESLint and Stylelint; canonical BE uses its Elixir lint workflow. [Commit](https://github.com/mastodon/mastodon/commit/7f3c5bd217db57a9622df577dcdd94ccc5fd766b) |
| R486 | #41809 | a6ada47f4889a0c39dbe87914c26d875d858ba2e | No transfer: the local FE uses Tailwind 4 through @tailwindcss/postcss and does not declare or resolve postcss-preset-env. [Commit](https://github.com/mastodon/mastodon/commit/a6ada47f4889a0c39dbe87914c26d875d858ba2e) |
| R487 | #41807 | d811122ce923cafd5eb9578717ecb55599df71a5 | No transfer: translated Mastodon and Rails locale keys do not match the local FE English source strings. Exact-source comparison found no safe frontend translation entries to copy. [Commit](https://github.com/mastodon/mastodon/commit/d811122ce923cafd5eb9578717ecb55599df71a5) |
| R488 | #41808 | e7e03531aae3ba7efb20bdee9070b4228491fb7e | Implemented in canonical FE tooling: refreshed the existing eslint-plugin-jsdoc dependency from 65.4.10 to 65.5.2. The upstream target 65.5.0 and local 65.5.2 resolution both clear the one-week age gate; 65.5.2 supports the local ESLint 10 range. This is development tooling and does not change the runtime bundle. [Commit](https://github.com/mastodon/mastodon/commit/e7e03531aae3ba7efb20bdee9070b4228491fb7e) |

Six unique Mastodon commits were reviewed. R483-R485 update Ruby-only packages. R486 updates postcss-preset-env, which the canonical FE does not use. R487 adds translations whose source strings do not exactly match the local FE English catalog, so no translation was copied. R488 updates the shared JSDoc lint plugin in the FE development toolchain to the latest version allowed by the one-week package-age gate. No BE or FE runtime source changed.

Counts after R488 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 492 / 33 / 42; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 890 / 95 / 1,211. Remaining values are arithmetic. Non-ActivityPub Discourse remains excluded. The six commits were selected from current first-parent history after checking their full SHAs against the canonical audit.

The FE TypeScript check passed after the tooling update. Tests and production build were not run for this lint-only dependency change; no runtime artifact changed and no production deployment was needed. No BE runtime source changed.

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 33/492 (6.7%). No duplicate commit was credited.
## Mastodon R489-R494 dependency, stylesheet, and About-page review, 2026-11-29

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R489 | #41796 | 3b6ac4c1935174e3c65bd8e471d9b6b75a40188e | No transfer: the canonical FE does not declare or resolve @formatjs/unplugin; its locale extraction uses the FormatJS CLI. [Commit](https://github.com/mastodon/mastodon/commit/3b6ac4c1935174e3c65bd8e471d9b6b75a40188e) |
| R490 | #41797 | 075f7506afa2380bc91494ee3af42b23d0034bd9 | No transfer: the Mastodon update changes Chromatic and MSW versions. The canonical FE has no Chromatic, Storybook, or MSW dependency to update. [Commit](https://github.com/mastodon/mastodon/commit/075f7506afa2380bc91494ee3af42b23d0034bd9) |
| R491 | #41795 | d601964ac2eb4c0b423dba96283c25ac26dd8b76 | No transfer: removes selectors from Mastodon-specific stylesheets whose file owners and selectors are absent from the canonical FE. [Commit](https://github.com/mastodon/mastodon/commit/d601964ac2eb4c0b423dba96283c25ac26dd8b76) |
| R492 | #41835 | 142b71643a1cab6d55e2c166e2ac6186922d4689 | No transfer: the patch updates a source-compiled FFmpeg in the Mastodon image. Canonical BE installs Ubuntu 22.04 distribution FFmpeg and its media transform pins /usr/bin/ffmpeg; adopting the source build would change the container and codec architecture. [Commit](https://github.com/mastodon/mastodon/commit/142b71643a1cab6d55e2c166e2ac6186922d4689) |
| R493 | #41830 | a0a06e1e1ca19dbf9e91fe4e7e4f4b939fc411f7 | No transfer: this guards Mastodon server-contact fields in its instance information view. The canonical FE About route renders localized site pages and has no admin contact card or contact.email field. [Commit](https://github.com/mastodon/mastodon/commit/a0a06e1e1ca19dbf9e91fe4e7e4f4b939fc411f7) |
| R494 | #40857 | fe0534c6f41e772295a6c70430a21219a8a787ae | No transfer: updates a Ruby dependency lockfile; neither canonical repository has a Ruby dependency graph. [Commit](https://github.com/mastodon/mastodon/commit/fe0534c6f41e772295a6c70430a21219a8a787ae) |

Six unique Mastodon commits were reviewed. R489-R490 update FE packages that the canonical FE does not use. R491 removes styles from Mastodon-owned files absent locally. R492 changes Mastodon's source-built FFmpeg image; canonical BE deliberately uses the Ubuntu distribution binary at /usr/bin/ffmpeg. R493 guards a Mastodon contact card that the local About page does not implement. R494 is a Ruby lockfile change. No patch transfers.

Counts after R494 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 498 / 33 / 36; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 896 / 95 / 1,205. Remaining values are arithmetic. Non-ActivityPub Discourse remains excluded.

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 33/498 (6.6%). No duplicate commit was credited. No runtime source changed, so no build or production deployment was needed.
## Mastodon R495-R500 posting preferences, dependency, and composer review, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R495 | #41840 | 47c3a7dafa52551850756744e189beb447fc2c48 | No transfer: the canonical FE has its own single defaultPrivacy selector and no Mastodon split-default-privacy redesign branch, legacy settings form, or coupled discoverability control. [Commit](https://github.com/mastodon/mastodon/commit/47c3a7dafa52551850756744e189beb447fc2c48) |
| R496 | #41760 | b2228ee77a76a26c29f694e4bfbb22e7b3a61d26 | Implemented in canonical FE tooling: updated type-fest from 5.10.0 to 6.0.3. The FE directly uses PartialDeep in its test-fixture factory; 6.0.3 cleared the one-week age gate, and the TypeScript check passed. No runtime dependency changed. [Commit](https://github.com/mastodon/mastodon/commit/b2228ee77a76a26c29f694e4bfbb22e7b3a61d26) |
| R497 | #41843 | 2cb09126f29cfc97f9b50c415f3aab753bc5c49f | No transfer: the canonical FE does not declare or resolve @formatjs/unplugin; it uses the FormatJS CLI for locale extraction. [Commit](https://github.com/mastodon/mastodon/commit/2cb09126f29cfc97f9b50c415f3aab753bc5c49f) |
| R498 | #41837 | f08a0fc3ab18e1b6cf7b63b7dd43bbd9788f1d0a | No transfer: updates a Ruby Bootsnap lockfile entry; neither canonical repository has a Ruby dependency graph. [Commit](https://github.com/mastodon/mastodon/commit/f08a0fc3ab18e1b6cf7b63b7dd43bbd9788f1d0a) |
| R499 | #41844 | c6a462d21dffddf6d006c43ca3586cbc89568907 | No transfer: changes Ruby setup in Mastodon CI workflows. The canonical FE and BE do not use ruby/setup-ruby or Ruby workflows. [Commit](https://github.com/mastodon/mastodon/commit/c6a462d21dffddf6d006c43ca3586cbc89568907) |
| R500 | #41845 | 38fed42d584cdfa059d02f1ec7bbf81a6f01c739 | No transfer: the patch scopes overflow for Mastodon fullscreen textarea wrappers. The canonical FE uses a Lexical ContentEditable editor with no matching textareaWrapper or fullscreen scroll container. [Commit](https://github.com/mastodon/mastodon/commit/38fed42d584cdfa059d02f1ec7bbf81a6f01c739) |

Six unique Mastodon commits were reviewed. R496 updates the canonical FE test-fixture type dependency because it directly uses PartialDeep; type-fest 6.0.3 passed the local TypeScript check. R495 and R500 address Mastodon Rails settings and its own composer DOM, which the FE does not share. R497 has no local package, and R498-R499 are Ruby-only. No runtime source changed.

Counts after R500 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 504 / 34 / 30; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 902 / 96 / 1,199. Remaining values are arithmetic. Non-ActivityPub Discourse remains excluded.

The FE TypeScript check passed after the type-fest update. Tests and production build were not run for this tooling-only change; no production artifact changed and no deployment was needed. No BE runtime source changed.

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 34/504 (6.7%). No duplicate commit was credited.
## Mastodon R507-R512 workflow and advanced-composer screen, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R507 | #41224 | 60c8bd6c1c55d998dacc40acecb29b03bc5993fe | No transfer: Docker build-push action update is confined to Mastodon GitHub Actions; canonical BE and FE have no `.github/workflows` owner. Patch not retrieved. [Commit](https://github.com/mastodon/mastodon/commit/60c8bd6c1c55d998dacc40acecb29b03bc5993fe) |
| R508 | #41229 | db3cffe4f1229361d81b2cbdb560714f7001d659 | No transfer: Docker metadata action update is confined to Mastodon GitHub Actions; canonical BE and FE have no `.github/workflows` owner. Patch not retrieved. [Commit](https://github.com/mastodon/mastodon/commit/db3cffe4f1229361d81b2cbdb560714f7001d659) |
| R509 | #41230 | f6e6c8f235d52584f8971239b484934257298641 | No transfer: Buildx action update is confined to Mastodon GitHub Actions; canonical BE and FE have no `.github/workflows` owner. Patch not retrieved. [Commit](https://github.com/mastodon/mastodon/commit/f6e6c8f235d52584f8971239b484934257298641) |
| R510 | #41221 | 99e4b8c55b87f6487e8a91abd315f43a0a98376c | No transfer: Ubuntu runner image update is confined to Mastodon GitHub Actions; canonical BE and FE have no `.github/workflows` owner. Patch not retrieved. [Commit](https://github.com/mastodon/mastodon/commit/99e4b8c55b87f6487e8a91abd315f43a0a98376c) |
| R511 | #41235 | efc832dc8f2e2f2ee27cf6bdd5e4ee8cdc1a69af | No transfer: paths-filter action update is confined to Mastodon GitHub Actions; canonical BE and FE have no `.github/workflows` owner. Patch not retrieved. [Commit](https://github.com/mastodon/mastodon/commit/efc832dc8f2e2f2ee27cf6bdd5e4ee8cdc1a69af) |
| R512 | #41340 | e15851a2aa6a586a62b615d294668b121f31434c | No transfer: this adjusts composer padding for Mastodon advanced columns. Canonical FE composition opens in a modal, and the shared main layout already reserves mobile navigation space; there is no matching inline column-composer overlap. [Commit](https://github.com/mastodon/mastodon/commit/e15851a2aa6a586a62b615d294668b121f31434c) |

Six unreceipted Mastodon commits were screened after exact SHA and PR checks against the canonical audit, delta, matrix, and source-inventory receipt join. R507-R511 touch only GitHub Actions workflow files, which have no corresponding owners in either canonical repository, so their patches were dropped before retrieval. R512's patch was reviewed and does not match the local modal-composer layout. No patch transfers.

Counts after R512 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 510 / 35 / 24; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 908 / 97 / 1,193. Remaining values are arithmetic. The reconstructed Mastodon Git range remains 518 commits while the saved matrix denominator is 534; counts continue to use the existing matrix until that denominator is reconciled. Non-ActivityPub Discourse remains excluded.

No source or runtime changes resulted. No build, test, or deployment was needed.
## Mastodon R513-R518 translations, composer, and UI component review, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R513 | #41396 | f772ccbeafd0c974c871f7b7f24cb9c54255608c | No transfer: seven changed frontend locale keys have no exact English-source match in canonical FE; the remaining changes are Mastodon Rails locales. [Commit](https://github.com/mastodon/mastodon/commit/f772ccbeafd0c974c871f7b7f24cb9c54255608c) |
| R514 | #41391 | 030cfdde4fe7d8cf41050e65c50940f88cb04791 | No transfer: this consolidates Mastodon's redesigned composer and deletes its legacy composer. Canonical FE already uses one Lexical composer in a modal and has no parallel legacy branch. [Commit](https://github.com/mastodon/mastodon/commit/030cfdde4fe7d8cf41050e65c50940f88cb04791) |
| R515 | #41392 | e9a9402622ab1a732ad2374c69139d735e8a3a21 | No transfer: the button update depends on Mastodon's redesign button/menu system and removes its feature-flagged legacy path. Canonical FE uses separate Tailwind components and has no matching branch. [Commit](https://github.com/mastodon/mastodon/commit/e9a9402622ab1a732ad2374c69139d735e8a3a21) |
| R516 | #41388 | 0cdf6f8a902a3800c7cdf3ea230cb93458aafa1f | No transfer: this changes dozens of Mastodon Sass declarations from weight 500 to bold. Canonical FE has no matching Sass owners or identified emphasis defect; its Tailwind weight utilities express separate design choices. [Commit](https://github.com/mastodon/mastodon/commit/0cdf6f8a902a3800c7cdf3ea230cb93458aafa1f) |
| R517 | #41387 | ec8bab694b72a7697dc40a3c8a069f8c50ef19ba | No transfer: canonical FE already clips galleries with a rounded outer container and uses 2px tile gutters with item rounding. Mastodon's change targets a flush-tile layout. [Commit](https://github.com/mastodon/mastodon/commit/ec8bab694b72a7697dc40a3c8a069f8c50ef19ba) |
| R518 | #41386 | 8afe0a2a3b3a0032fef61e27e7b98e211e37a577 | No transfer: canonical FE already has `async-components.ts`; Mastodon renames a JavaScript module and updates its import path. [Commit](https://github.com/mastodon/mastodon/commit/8afe0a2a3b3a0032fef61e27e7b98e211e37a577) |

Six unreceipted Mastodon commits were reviewed after exact SHA and PR checks against the canonical audit, delta, matrix, and R5 source-inventory receipt join. The locale change had seven frontend message keys and zero exact English-source matches. The composer and button changes consolidate Mastodon's own redesign system. The broad typography edits target Mastodon Sass selectors. The gallery change does not match the canonical FE's guttered tiles, and the TypeScript conversion is already present locally. No patch transfers.

Counts after R518 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 516 / 35 / 18; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 914 / 97 / 1,187. Remaining values are arithmetic. The reconstructed Mastodon Git range remains 518 commits while the saved matrix denominator is 534; counts continue to use the existing matrix until reconciled. Non-ActivityPub Discourse remains excluded.

No source or runtime changes resulted. No build, test, or deployment was needed.

## Mastodon R519-R524 thread, locale, and action-state review, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R519 | #41383 | 21b6cce1186f63a2bf1021d241cdcab6f2866549 | No transfer: canonical thread status already draws the reply connector across the full row with absolute positioning and separate top/bottom segments. [Commit](https://github.com/mastodon/mastodon/commit/21b6cce1186f63a2bf1021d241cdcab6f2866549) |
| R520 | #41372 | 6909ede3b29e9f7ccd7ae8f4b9ed98430ffe111b | No transfer: only one changed locale value equals the English source, and canonical FE does not ship a Belarusian locale. Server locale changes do not apply to the Elixir BE. [Commit](https://github.com/mastodon/mastodon/commit/6909ede3b29e9f7ccd7ae8f4b9ed98430ffe111b) |
| R521 | #41374 | f943e0583be804bb062e5c9a4f8e65e2a05e5346 | No transfer: the Alt+X behavior targets Mastodon's redesigned textarea and content-warning field. Canonical FE uses a Lexical contenteditable editor and an autosuggest warning input; adding this shortcut would have no matching focus contract. [Commit](https://github.com/mastodon/mastodon/commit/f943e0583be804bb062e5c9a4f8e65e2a05e5346) |
| R522 | #41369 | b0555670b3d24d6e4a977a6bc3894daa128123fa | No transfer: theme-color tokens and column/search selectors are Mastodon Sass owners, with no direct equivalent in canonical FE's Tailwind styling. [Commit](https://github.com/mastodon/mastodon/commit/b0555670b3d24d6e4a977a6bc3894daa128123fa) |
| R523 | #41368 | daa9988172f8831e4a8ddc8d35c8878c38663f91 | Implemented in canonical FE: disabled post action buttons now show a not-allowed cursor and theme-aware muted text. The existing quote-menu permission behavior was already present. [Commit](https://github.com/mastodon/mastodon/commit/daa9988172f8831e4a8ddc8d35c8878c38663f91) |
| R524 | #41367 | 959f847e6465bfbecb8a43a818ddf4f5986b6bb5 | No transfer: removes a Ruby version matrix entry from Mastodon GitHub Actions. Canonical BE and FE have no matching workflow owner; the patch was dropped before retrieval. [Commit](https://github.com/mastodon/mastodon/commit/959f847e6465bfbecb8a43a818ddf4f5986b6bb5) |

Six unique Mastodon commits were reviewed after exact SHA and PR checks against the canonical audit, delta, matrix, and R5 source-inventory receipt join. R519-R523 patches were examined; R524 was screened by changed path and dropped before patch retrieval. Only R523 transferred. No duplicate patch rereads occurred. Pleroma remained at R268 with no new unreceipted SHA in the pinned inventory join.

Counts after R524 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 522 / 36 / 12; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 920 / 98 / 1,181. Remaining values are arithmetic. The Mastodon inventory discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the existing denominator is retained. Non-ActivityPub Discourse remains excluded.

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 36/522 (6.9%). This batch's one useful transfer came from Mastodon #41368.

Canonical FE TypeScript checking and production build passed; tests were not run. The adapted button state is in src/components/status-action-button.tsx and CHANGELOG.md. The full canonical FE artifact was deployed to social-b then social-a. Both ended ready and undrained; direct routes and public asset hashes passed. Release details are recorded in .codex-deploy/uf-upstream-r519-r524-20261130T0136Z-fe/release-receipt.json. No BE runtime source changed.


## Mastodon R525-R530 composer and frontend review, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R525 | #41364 | 68f6e597ee81f9146f0aeb876150cd389af5991e | Implemented in canonical FE: a content warning by itself no longer makes a blank post publishable. The existing optional-warning wording and draft behavior remain; validation now requires body text, media, a poll, or a quote. [Commit](https://github.com/mastodon/mastodon/commit/68f6e597ee81f9146f0aeb876150cd389af5991e) |
| R526 | #41363 | cea9fc7c6fe51241c096db6b282fd5c477de088d | No transfer: canonical FE already uses patched @agulbra/uts58 0.2.6, newer than this 0.2.5 update. [Commit](https://github.com/mastodon/mastodon/commit/cea9fc7c6fe51241c096db6b282fd5c477de088d) |
| R527 | #41365 | 7a5c26328b4c6ec4a44d646053664ed584e91e25 | No transfer: canonical FE has no standalone composer route; its modal composer and global draft-recovery owner have no matching headless navigation-warning path. [Commit](https://github.com/mastodon/mastodon/commit/7a5c26328b4c6ec4a44d646053664ed584e91e25) |
| R528 | #40985 | 2ca97aa55c952bc1eda235177cff6ea174f9be1b | No transfer: formatting-only JSX lint cleanup in Mastodon's notification component, with no functional behavior to adapt. [Commit](https://github.com/mastodon/mastodon/commit/2ca97aa55c952bc1eda235177cff6ea174f9be1b) |
| R529 | #40945 | e6017ad0ddfd6935072c26394f2485574a58640d | No transfer: canonical FE uses its own FormattedNumber-based short-number utility and does not pass the unused rawNumber value. [Commit](https://github.com/mastodon/mastodon/commit/e6017ad0ddfd6935072c26394f2485574a58640d) |
| R530 | #41160 | 6aaae289e7dfe9f548524af158eb34807a103a64 | No transfer: the patch changes only Mastodon Storybook stories; canonical FE has no story files or matching story owner. [Commit](https://github.com/mastodon/mastodon/commit/6aaae289e7dfe9f548524af158eb34807a103a64) |

All six candidates had zero exact SHA and PR hits across the current audit, delta, matrix, continuity ledger, review receipts, and R5 source-inventory join. All six patches were fetched once and reviewed; no duplicate patch rereads occurred. Only R525 transfers. The R525 adaptation separates post-body validation from warning text while retaining warning text in draft visibility and length accounting. Pleroma remains unchanged: its current inventory join has zero candidates without an existing receipt disposition.

Counts after R530 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 528 / 37 / 6; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 926 / 99 / 1,175. Remaining values are arithmetic. The Mastodon range discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix); the saved denominator is retained. Non-ActivityPub Discourse remains excluded.

Pleroma has the most adopted changes (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 37/528 (7.0%). This batch's useful transfer came from Mastodon (1/6).


Canonical FE type checking and production build passed; tests were not run. The complete artifact uf-upstream-r525-r530-20261130T0222Z-fe was deployed to social-b then social-a. Both nodes ended ready and undrained with two cluster members; direct route/API checks and public route/hash checks passed. Each rollback archive contains 88 files and was retained. Release staging was removed. Journal review found one outbound featured-collection fetch returning HTTP 500 from wolfgirl.bar on social-b, with zero local HTTP 500, static-file, or controller errors. The observed /readyz 503 responses were during the intentional drains and recovered before traffic was restored. No BE runtime source changed.


## Mastodon R531-R536 typography, API, and sensitive-media review, 2026-11-30

| Review | PR | SHA | Disposition |
| --- | ---: | --- | --- |
| R531 | #41362 | 4bef1d5004082f68a1005d7edda773de9120009d | No transfer: canonical FE uses the system font stack and has no Inter Semibold/Medium mapping. Patch not retrieved after the local font-owner screen. [Commit](https://github.com/mastodon/mastodon/commit/4bef1d5004082f68a1005d7edda773de9120009d) |
| R532 | #40873 | 9ac0adeab4eaf93e392412901c1032b1f8306790 | No transfer: this prepares Mastodon's PropTypes declarations for React Intl linting; canonical FE uses TypeScript props and has no PropTypes declarations. Patch not retrieved after the local-owner screen. [Commit](https://github.com/mastodon/mastodon/commit/9ac0adeab4eaf93e392412901c1032b1f8306790) |
| R533 | #41361 | 3808a5596a759f458b44f1030b0a19c9c8a85fcc | No transfer: the subject adds WebAuthn spec coverage, and neither canonical FE nor BE has a WebAuthn/passkey subsystem to adapt. Dropped before patch retrieval. [Commit](https://github.com/mastodon/mastodon/commit/3808a5596a759f458b44f1030b0a19c9c8a85fcc) |
| R534 | #41343 | c453ffacd8e1bb60453264fd9e0323d98984bb11 | No transfer: fixes percent substitution in Mastodon's Rails terms/privacy serializers. Canonical BE has no matching Rails serializer or API response. [Commit](https://github.com/mastodon/mastodon/commit/c453ffacd8e1bb60453264fd9e0323d98984bb11) |
| R535 | #41356 | 66c12173f288ee022a80a77516379325a49daf7c | Implemented in canonical FE: sensitive video link cards retain their text and blurhash, then require a separate Show media action before revealing the preview. The existing Open media preview action still controls remote iframe activation. [Commit](https://github.com/mastodon/mastodon/commit/66c12173f288ee022a80a77516379325a49daf7c) |
| R536 | #41359 | e60018109f5093e43367e328cbc4c228b250255f | No transfer: Mastodon's Custom Feed editor has no matching canonical FE owner. Patch not retrieved after the local-owner screen. [Commit](https://github.com/mastodon/mastodon/commit/e60018109f5093e43367e328cbc4c228b250255f) |

All six candidates passed exact SHA and PR checks with zero prior hits. R534 and R535 patches were retrieved, hashed, and reviewed once. R531-R533 and R536 were screened by subject and local ownership; their patches were not retrieved. No duplicate patch rereads occurred. Pleroma's pinned upstream head is unchanged. The R5 join has 122 exact SHA+PR matches, 95 PR-context matches, and zero no-receipt-hit rows; its 69-commit arithmetic remainder still needs reconciliation and is not treated as complete.

Counts after R536 (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 534 / 38 / 0; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 932 / 100 / 1,169. The saved Mastodon denominator remains 534; the reconstructed first-parent range count of 518 is still discrepant. Non-ActivityPub Discourse remains excluded.

Pleroma has the highest implemented count (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 38/534 (7.1%); the useful transfer in this batch came from Mastodon (1/6).

The adapted FE source is in src/components/preview-card.tsx, src/components/status-media.tsx, src/locales/en.json, and CHANGELOG.md. Locale generation and i18n:check, TypeScript checking, and production build passed; tests were not run. Full canonical FE artifact uf-upstream-r531-r536-20261130T0307Z-fe was deployed social-b then social-a. The 1,987-path artifact has 1,984 build-owned paths and 3 instance paths; each node wrote 889 files, added 804 paths, and retained prior hashed paths. Both nodes ended ready and undrained with two connected nodes. Direct route/API checks and public route/hash checks passed. Temporary staging was removed; each 85-file rollback archive and manifest was retained. Journal review found zero HTTP 500, static-file, or controller-error matches and zero error-priority entries on either node. No BE runtime source changed.

## Pleroma receipt reconciliation and canonical FE deployment closure, 2026-11-30

The pinned Pleroma source inventory has 217 commit rows in UPSTREAM_PLEROMA_SHA_PR_CROSSWALK_2026-11-29.tsv. All rows now map to existing review receipts: 125 exact full-SHA receipts and 92 commits covered by 21 previously reviewed PRs. The 92 PR-context rows group as #8010=2, #8013=2, #8014=2, #8015=2, #8019=3, #8021=3, #8022=3, #8023=2, #8029=2, #8031=2, #8033=3, #8034=6, #8040=24, #8042=3, #8044=3, #8045=1, #8046=1, #8051=2, #8059=6, #8061=15, and #8065=5. Receipt-source attribution is 205 rows in this audit, 10 in the matrix follow-up, and 2 in the continuity ledger. There are no rows without a documented receipt.

The previous Pleroma count was 220 total / 151 reviewed / 43 implemented / 69 remaining. The 69 arithmetic remainder is now reconciled to the existing SHA and PR dispositions. This is a receipt-accounting correction, not 69 new patch inspections. No previously reviewed patch was reopened. R266-R268 keep their direct dispositions and were not counted again. The #8017 SHA in the R111 record is corrected to 90479b3415b6692cc5c903a606610a5371bf11fb, matching the source inventory and crosswalk; the patch was not reread.

The official refs still match the pinned review heads: Mastodon main at b883ea22f980049fbcde03bd4e4e82a7bc22470f and Pleroma develop at aea24a97c41525780e3911ea219b7d2851f5062f. No new upstream commit appeared in this check.

Current counts (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 534 / 38 / 0; Pleroma 220 / 220 / 43 / 0; total in scope 2,101 / 1,001 / 100 / 1,100. The saved Mastodon total of 534 remains 16 above the reconstructed 518-commit first-parent range; this denominator discrepancy is still open. Non-ActivityPub Discourse remains excluded.

Pleroma has the highest absolute implementation count at 43. Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Pleroma is 43/220 (19.5%) and Mastodon is 38/534 (7.1%).

The user's full-canonical-FE direction for the older R159 hold is already satisfied by later rollouts. R159 was included in the canonical release sequence through R211-R268 and superseded by R536. The current R536 artifact was built from canonical FE 3.9.0 at HEAD 60052f1d879bf81b0bfa2948a50da672d7a8ffb7 (archive SHA-256 3c8071aac876b9ad6b46ec7b46de4b4609c82d83600e70b7df718ccbbfee3b36, manifest SHA-256 06c7d207f78a7073409a3af21ce36d38e3be0355fab616c5a65b7e49762f7d7d) and was deployed social-b then social-a. Direct readiness checks at 2026-11-30 04:26 UTC report both node IDs ready, healthy, undrained, and connected to two cluster members. No redeployment was needed in this reconciliation.

## R266 live BE source verification, 2026-11-30T04:41Z

Read-only checks through the current Proxmox owners found the R266 language field and create/update casts in both live copies of lib/pleroma/user.ex at lines 199, 1145, and 1427. Live social-a and social-b hashes match for this file. The other three R266 rollout files, lib/pleroma/web/api_spec/operations/account_operation.ex, lib/pleroma/web/mastodon_api/views/account_view.ex, and CHANGELOG.md, match the current canonical hashes on both nodes.

The canonical user.ex hash is 6b11065609b2b48d03808711c273762ad0f28ded7ef4b24254875f3317c2cb91; the live A/B hash is 02553d75f57e0bdd525c56e46c09f68e46c2dfac76056dd1c8b8f49421fb3b26. The feature's language field and cast paths are present live, but this file-level divergence means full canonical/live BE source parity is still not claimed. No overwrite or new BE deployment was made. Both BE nodes remain ready.

## Mastodon range count boundary check, 2026-11-30T04:50Z

The first Mastodon source-inventory commit is 2bc820fb8426465a4e8c33df3bb3ae415cf2b12f; its parent is f045f6b43fa813564ddeaeffd8d7736e0ef19835. The pinned current main head is b883ea22f980049fbcde03bd4e4e82a7bc22470f. In the local history snapshot, the shallow boundary is an ancestor of that starting head. Git counts 518 commits from f045f6b to b883ea2 both across all reachable parents and on first-parent.

The saved Mastodon matrix remains 534 total / 534 reviewed / 38 implemented / 0 arithmetic remaining, which is 16 above this exact 518-commit interval. The matrix count is retained pending exact membership reconciliation. Do not treat those 16 as an unreviewed queue or reread patches based on the denominator difference alone.


## Mastodon source-window receipt reconciliation, 2026-11-30

The pinned Mastodon main range from the parent of 2bc820fb8426465a4e8c33df3bb3ae415cf2b12f (f045f6b43fa813564ddeaeffd8d7736e0ef19835) through b883ea22f980049fbcde03bd4e4e82a7bc22470f contains 518 first-parent commits. The matrix was already cumulative before this boundary: at R210 it recorded 479 Mastodon commits, and R211-R268 added 55 new Mastodon review credits, bringing the saved cumulative total to 534. Keep the cumulative matrix count and the exact current Git range as separate quantities.

The 382-row Mastodon source inventory and 317-row appended delta share 239 SHAs, for 460 unique rows across those two tables. The remaining 58 SHAs are present in the combined audit and matrix records. Commit-link extraction found 512 unique Mastodon URLs: 507 point into the pinned range and five are older than its base. Eleven in-range SHAs without commit URLs appear as full SHA entries with dispositions in the audit or matrix. The resulting record set covers all 518 SHAs in the pinned range; no patch was reopened to establish this.

The five out-of-window commits are #36104 (2026-07-22), #39916 (2026-07-22), #39969 (2026-07-27), #39983 (2026-07-29), and #41132 (2026-10-18). They precede the current range and are excluded from its queue. Their earlier audit records remain the source of any previous disposition.

The saved Mastodon aggregate remains 534 total / 534 reviewed / 38 implemented / 0 remaining, while the exact current main range is 518 commits. The 16-row aggregate difference is a historical matrix membership issue, not evidence of 16 unreviewed commits in the pinned range. No new review credit, source edit, build, or deployment resulted from this reconciliation.

## Mastodon R537-R583 source-window receipt correction, 2026-11-30

The R5 SHA/PR join found 77 Mastodon rows without a receipt in the original 382-row inventory. Thirty later matched exact rows in the consolidated delta; the remaining 47 were the unreviewed queue. A first manual queue transcription listed 43; the source join exposed four omitted rows (#41341, #41349, #41350, and #41351) before this batch was finalized.

R537-R583 now records all 47 exact SHA/PR candidates. Seventeen patches were fetched and scope-reviewed; 30 commits were dropped before patch retrieval after owner, workflow, dependency-version, or architecture checks. All 47 have dispositions and zero were adapted. No duplicate SHA or PR hit existed for this queue. Five SHA-only context rows were confirmed against the existing R169, R426, and R472-R474 audit entries without reopening their patches.

The exact pinned Mastodon first-parent range remains 518 commits. Before this batch, 471 had a receipt or recorded disposition; this batch closes the remaining 47, leaving 518/518 accounted and zero unreceipted commits in the range. The saved cumulative Mastodon matrix denominator remains 534, which is 16 above that exact range and still has a separate membership-provenance difference. No code, build, test, or deployment change resulted from R537-R583.

Per-commit dispositions are recorded in UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv and in the matching R537-R583 review receipt under the workspace .codex-deploy directory.
