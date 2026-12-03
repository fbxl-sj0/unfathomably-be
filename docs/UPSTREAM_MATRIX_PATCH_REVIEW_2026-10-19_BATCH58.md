# Upstream matrix patch review, batch 58

## Discourse ActivityPub plugin

- Repository: `discourse/discourse-activity-pub`, default branch `main`.
- Commit window: 2026-10-12T00:00:00Z through 2026-10-20T00:00:00Z, using
  committer timestamps.
- Current head observed: [`d89d1b0131bbce4dc4102b1409f797be39b41961`](https://github.com/discourse/discourse-activity-pub/commit/d89d1b0131bbce4dc4102b1409f797be39b41961),
  committed 2026-10-19T10:03:43Z. The official GitHub commits API returned one
  commit in the window.
- Patch review: `I18N: Update translations (#342)` changes only
  `config/locales/client.fr.yml` and `config/locales/server.fr.yml`. No
  federation behavior, API contract, or security logic changed.
- Disposition: no BE/FE source change, product changelog entry, test, or
  deployment is warranted for this commit.

## Iceshrimp JS source-access boundary

- Repository: `iceshrimp/iceshrimp`, branch `dev`; the current-head subject
  remains `Always enforce secureMode` at
  [`feee759dc4e8b54c96917a82da654589f490c5cb`](https://iceshrimp.dev/iceshrimp/iceshrimp/commit/feee759dc4e8b54c96917a82da654589f490c5cb).
- A bounded read-only request to the official `.patch` URL returned HTTP 302
  to `/user/login`, followed by the Forgejo sign-in page. The `.diff` route
  also returned the sign-in page. The search index confirms the commit title,
  but provides no patch body.
- Disposition: keep this security-sensitive commit unreviewed. Do not infer its
  behavior or make a speculative security change from the title. Revisit only
  when the patch is available through an authoritative public route or the
  project provides the diff.

## Audit accounting

- One additional mapped repository head was refreshed and its sole in-window
  commit was patch-reviewed (Discourse ActivityPub plugin).
- Iceshrimp JS remains a known source-access gap. This does not resolve the
  conflicting historical aggregate head counts or establish whole-matrix
  completion.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH58.md -->
