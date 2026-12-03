# Matrix Current-Head Review: Bonfire, Dokieli, Ghost ActivityPub, XWiki

## Scope

This batch refreshes four official repository heads and reviews the most relevant recent changes. It is not a claim that four new unique lanes have been completed; these observations still need joining against the existing SHA reference index.

| Project | Repository / branch | Current head observed | Commit date |
| --- | --- | --- | --- |
| Bonfire | `bonfire-networks/bonfire-app` / `main` | `b76a51b8fbc8003eebb2ed0f68c057ad08ec0597` | 2026-10-19 |
| dokieli | `linkeddata/dokieli` / `main` | `97fe0ceb59f22d5511f8e4b983d70b89adba35dc` | 2026-10-19 |
| Ghost ActivityPub | `TryGhost/ActivityPub` / `main` | `774a9c78a780e4415891aa931788730e68cd4371` | 2026-10-19 |
| XWiki ActivityPub | `xwiki-contrib/application-activitypub` / `master` | `808ff9cc4af29b4e298eee8ee152da7c373e66f5` | 2026-09-24 |

Current heads and patch details were obtained from the projects' public GitHub repository and commit APIs. The XWiki project page identifies the repository as an ActivityPub implementation; Ghost describes its ActivityPub service as a multi-tenant publishing server built with Fedify.

## Findings and dispositions

### Bonfire

- The root repository's latest commits are release, dependency-lock, and generated localization maintenance. The October 17 `perf` lock update pins new extension commits; it is not itself a production behavior patch.
- `bonfire_federate_activitypub` commit `7b630e8cef5892477cf0cb01213100a438b137b7` adds an integration test for an unlisted group configured to review joins. The remote user has `read` and `request` but not `see`; an incoming `Join` must create a pending request without adding membership. The inspected change adds a test, not runtime code.
- `bonfire_boundaries` commit `2be4ed0169bad584490c2bb2daaf648d151c2ae8` changes boundary preload to call `granted_verbs_query(current_user, object_ids)` rather than `granted_verbs_on(current_user, object_ids)`. The surrounding architecture uses Bonfire's ACL/boundary query model, which is not a direct Pleroma query helper. No blind port is selected without evidence of an equivalent per-card query in our own path.
- The other selected extension patches were primarily formatter, layout, test-format, or generated translation-context changes. No direct runtime behavior change was found in the reviewed excerpts.
- Bonfire federation commit `7b630e8cef5892477cf0cb01213100a438b137b7` adds a test for an unlisted group whose ACL grants `read` and `request` but not `see`; the Join creates a pending request without membership. Unfathomably has no equivalent three-verb ACL model. Its closest local case is a non-indexable, members-only group: the existing incoming-Join test now asserts that the request stays pending and does not become a follow. This is analogous coverage, not exact Bonfire permission parity, and has not been run. No visibility rule was relaxed.

### dokieli

- The newest commits add public/private folder access controls and private-document/annotation visibility handling for dokieli's Solid storage workflows.
- These are Solid ACL and document-container operations, not ActivityPub actor or object semantics. Unfathomably has no equivalent Solid ACL/container model, so these UI and storage changes are not directly portable.
- Subject-level review only; no patch-level implementation change selected.

### Ghost ActivityPub

- The newest 15 commits observed are dependency, package-manager, lockfile, and build-image maintenance.
- No product behavior patch was selected from this head batch. The dependency changes were not treated as candidates for an unrelated BE/FE dependency update.

### XWiki ActivityPub

- Commit `7ec4ee9b5e9de177795c010b9b696553fd968bbc` fixes Jackson's default epoch-millisecond output for ActivityStreams date fields by serializing dates as ISO-8601 strings while continuing to accept old numeric timestamps on input. Unfathomably's ActivityPub builder already has explicit `DateTime.to_iso8601/1` paths; the reviewed XWiki patch does not establish a matching local defect. A builder-wide regression assertion remains useful if later evidence indicates a numeric date can escape.
- Commit `e1d2ae3ad7417feaa2650069e04c8d4b9f48ce99` signs with the advertised public-key ID, falling back to `actor#main-key`, instead of signing with the bare actor ID. Unfathomably already signs with `user.ap_id <> "#main-key"`, and the actor view advertises that same ID. No port is needed.
- Commit `e82294a08f42c4498be13620a25e0f2f99d8124b` adds a local Docker/Caddy HTTPS Mastodon interoperability harness. The BE already has `build_scripts/unfathomably-xwiki-smoke.sh`; no duplicate harness was added.
- XWiki's current repository head is unchanged since September 24 in the observed public head response. The latest functional changes above were patch-reviewed; this does not establish that every older XWiki commit has been reviewed.

## Accounting

- Four current repository heads were refreshed in this batch. Net unique progress against the matrix's earlier head inventory is not claimed until the heads are joined to the SHA index.
- Three XWiki interoperability fixes were patch-reviewed; all were already covered or had an existing harness counterpart locally.
- Bonfire's ACL query optimization was inspected but not ported because no equivalent local query hotspot has been demonstrated.
- No product source, product changelog, or deployment was changed in this batch. No test was run.

## Next

1. Reconcile these four observed heads with the existing SHA index before adding them to a unique-coverage numerator.
2. Qualify the new non-indexable closed-group Join regression on a working Linux BE runner; do not describe it as coverage of Bonfire's separate `read + request` ACL semantics.
3. Continue current-head refresh and patch review with the remaining mapped repositories, prioritizing changed federation semantics and safety over generated translations and routine dependency churn.
