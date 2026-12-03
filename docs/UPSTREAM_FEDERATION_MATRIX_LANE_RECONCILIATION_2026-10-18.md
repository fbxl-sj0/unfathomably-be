# Federation Matrix Lane Reconciliation - 2026-10-18

## Scope

Use the saved 52-lane checkpoint as the denominator for this audit. The
canonical backend currently enumerates 51 source-backed projects, but that
shorter list must not silently narrow the agreed matrix.

The missing lane is FediGroups as a hosted ActivityPub group service. Its
documented workflow is a useful interoperability target: mentioning a group
shares a public post with the group's followers, and the service documents
support for Mastodon, Misskey, Firefish, Iceshrimp, Sharkey, Catodon, and
Friendica clients. See the [FediGroups help page](https://about.fedigroups.social/help).

## Commit-audit disposition

A public candidate repository exists at
[`guysoft/fedigroup`](https://github.com/guysoft/fedigroup). Its README describes
a federated simple-group service, but the official FediGroups home and help
pages do not link to it or attribute it to `fedigroups.social`. The live
NodeInfo URL could not be retrieved in this review, so it cannot establish the
host's server software either. Close the source question operationally:
FediGroups stays in the 52-lane behavior matrix, with no source-backed commit
history assigned to it. Keep `guysoft/fedigroup` as a rejected attribution
candidate, not as a FediGroups source or an additional matrix project.

The candidate repository's current main head is
[`dffaa991170b2d20929f6a58a6c1898fa351f303`](https://github.com/guysoft/fedigroup/commit/dffaa991170b2d20929f6a58a6c1898fa351f303),
dated 2023-08-07. Its latest patch catches `AttributeError` while resolving one
member's inbox so a malformed member does not abort the remaining group boost
fanout. Our outbound ActivityPub publisher schedules deliveries per inbox and
validates/cancels malformed inboxes independently, so no duplicate broad
exception handler was added. This reviews the public candidate patch, not the
hosted service's unknown deployed revision.

The 2026-10-01 recent-commit window is a different artifact: it contains
1,412 commit rows across 33 repository lanes. That active-window count is not
the complete application matrix and must not replace the 52-lane checkpoint.

## Accounting rule

Report progress separately for (1) matrix behavior lanes and (2) source-backed
commit heads. Keep FediGroups visible in the first count. The raw source census
has 53 rows: 52 mapped repositories and one rejected FediGroups attribution
candidate. Count only the 52 mapped repositories for source-head and patch
review progress. Reopen the attribution only if the service or its maintainers
publish a direct source link or confirm the mapping.

## 2026-10-18 scope clarification

- The matrix has 52 interoperability behavior lanes. The raw source census has 53 rows: 52 mapped repositories and one rejected FediGroups attribution candidate. FediGroups is behavior-only for commit-audit purposes, so the source-head denominator is 52.
- A resolved source head is not a patch-level review. Keep lane coverage, source-head resolution, commits screened, patches reviewed, and findings implemented as separate progress measures.

## Latest-source review checkpoint

- NodeBB's October 11-18 ActivityPub changes were patch-reviewed: remote category authorization (`58e565d4c978`), relay handshake trust (`2b76bc12aa44`), and federated emoji response headers (`db3581d4ff25`). The category-authorization lesson exposed an inbound parity gap for local moderator-only groups. A backend guard now checks local restricted groups addressed through `to`, `cc`, `audience`, and group-valued `attributedTo` before persistence. The outbound ActivityPub relay is not a trusted-peer registry, and local remote emojis do not use NodeBB's cached `/emoji/ap` route, so those two changes were not transplanted.
- GoToSocial's October 14 search overhaul (`49d891062d74`) was reviewed. It adds SQLite FTS5 and PostgreSQL trigram/full-text indexes plus search operators, but does not map as a wholesale change: the backend already uses PostgreSQL full-text search and optional Meilisearch, and the GoToSocial index/extension design would add a separate schema and operating burden. No direct change selected.
- Pleroma's latest head checked here is `687fa6e1b222` (October 4), a documentation merge. Its preceding captcha dependency change (`9c76e0686a017ba465a5b61ce18447a04f517dc9`) is already reflected locally at `captcha 1.0.4`; no dependency update selected.
- Akkoma's latest API-listed head checked here is `a69f0b9e328d` (October 5), with no newer commits in the October 11-18 window. This is a head check, not a patch-level audit of that commit.
- The inbound group-post guard and its regression tests are in canonical BE, and formatting passed. The focused test did not run: the Windows test environment cannot compile the existing `:majic` dependency because Erlang's include path contains spaces. Midcom has no Elixir/Mix runner. The change is unqualified and has not been deployed.
- The earlier `17/52` screened figure is withdrawn. It mixed behavior lanes with source heads and did not have a reconciled per-source patch ledger. Do not report a whole-matrix patch-review numerator until it is reconstructed against the 52 mapped repositories; keep the rejected FediGroups candidate out of that denominator.
- Owncast is reconciled: the canonical BE and workspace smoke/browser-workflow files match. The wide-runner difference is coverage scope, not an Owncast allowlist discrepancy; canonical BE retains the additional `activityrelay` and `smithereen` lanes and is authoritative.
- FediGroups is a hosted group service whose documented behavior uses ordinary federated accounts and public-post boosts. Its official home/help pages publish no implementation repository link; the live NodeInfo endpoint was not retrievable in this review. Treat it as a hosted behavior-only lane. Do not infer its implementation from `guysoft/fedigroup`, another unrelated group-actor repository, or a federation-directory software label.
- Diaspora's latest checked head is `f96527862dc1` (July 28, 2026), a Zeitwerk class-loading refactor. The federation retraction namespace change (`72bbc3150c37`) only updates class references and preserves the existing cross-actor retraction rejection test; no behavior change was selected for port.
