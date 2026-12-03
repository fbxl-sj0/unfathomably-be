# Upstream Matrix Patch Review - 2026-10-19 - Batch 36

## Scope

GoToSocial current-head audit from the official Codeberg repository. The 30
most recent commits were screened by subject and timestamp. The October 19
delta above the previously recorded October 14 head consists of three commits;
all three patches were inspected. Selected older behavior candidates were also
checked for local applicability. This is not a claim that all 30 commits
received line-by-line review.

Current observed head: `d02dc1533a89aa71aed9235ececfc6676795693f`.

## Patch-level findings

- `15c856abd268c66dca2ba2d12d5d6d197436f66d` tightens GoToSocial browser
  OAuth state handling by requiring each handler to read the specific session
  key for its stage, rather than falling back between authenticated and
  awaiting-2FA identities. Unfathomably's MFA challenge uses a separate,
  validated short-lived MFA token; the reviewed local OAuth/MFA path does not
  share that fallback model. No equivalent privilege-state defect was found.
- `bd5a35545679845f1873f2409a69da6fb35eff8b` changes a GoToSocial startup
  error into a warning when `host` and `account-domain` are not in the expected
  subdomain relationship. No corresponding `account-domain` setting or
  validation rule was found in Unfathomably; there is no validation to relax.
- `49d891062d746a17654f364b3b914b72bd393104` introduces full-text search
  across GoToSocial's SQLite and PostgreSQL database implementations. This
  change was already reviewed in the October 18 checkpoint and is recorded here
  only to reconcile the refreshed head; it is not counted as new audit
  progress. The earlier review found no wholesale port justified because
  Unfathomably already has PostgreSQL search and optional Meilisearch.
- `79562b78220d91c9d57cb53b93dfbeaf10e7ac65` delays media content type and
  length selection until after GoToSocial has recached/reprocessed a media
  attachment. That fixes stale metadata in its file-serving lifecycle. The
  reviewed Unfathomably architecture does not reprocess those stored media
  records during the corresponding request, so this ordering change is not
  directly portable. No content-length behavior was changed.
- `d02dc1533a89aa71aed9235ececfc6676795693f` makes GoToSocial's admin
  ActivityPub-URL debug view preserve a non-JSON remote response body instead
  of throwing while formatting it. This is diagnostic-UI hardening; no direct
  counterpart defect was established in this pass.
- `fad24a7789c516eb4831c7465eb03839f8d94e3a` logs that an existing migration
  which empties a stubbed-status mentions column may take several minutes. This
  improves operator visibility but changes neither migration semantics nor
  recovery behavior. No matching long-running migration with an equivalent
  silent phase was established here.
- `0be6d0eb85fae22c2d8f1e078849c02fe0fa0e47` fixes IPv6 Let's Encrypt
  registration by using `net.JoinHostPort` rather than concatenating an
  address and port. Unfathomably terminates public TLS at the separate Caddy
  tier and does not run this GoToSocial-style ACME listener in the BE, so this
  deployment-specific fix is not portable to the application source.

## Result

No GoToSocial-derived product-source change was justified by the reviewed
patches. The three-commit October 19 delta was patch-reviewed; the October 14
search overhaul was already reviewed in the October 18 checkpoint and was not
counted again. No product changelog, FE, or live deployment change was made.
No tests or build were run. The commit list was obtained from GoToSocial's
current Codeberg API; GitHub returned 404, so Codeberg is the authoritative
source for this lane.

## Upstream references

- [GoToSocial repository](https://codeberg.org/superseriousbusiness/gotosocial)
- [OAuth session-state fix](https://codeberg.org/superseriousbusiness/gotosocial/commit/15c856abd268c66dca2ba2d12d5d6d197436f66d)
- [Account-domain validation change](https://codeberg.org/superseriousbusiness/gotosocial/commit/bd5a35545679845f1873f2409a69da6fb35eff8b)
- [Full-text search implementation](https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104)
- [Media metadata recache fix](https://codeberg.org/superseriousbusiness/gotosocial/commit/79562b78220d91c9d57cb53b93dfbeaf10e7ac65)
- [ActivityPub URL debug response fix](https://codeberg.org/superseriousbusiness/gotosocial/commit/d02dc1533a89aa71aed9235ececfc6676795693f)
- [IPv6 certificate registration fix](https://codeberg.org/superseriousbusiness/gotosocial/commit/0be6d0eb85fae22c2d8f1e078849c02fe0fa0e47)
- [Migration progress log](https://codeberg.org/superseriousbusiness/gotosocial/commit/fad24a7789c516eb4831c7465eb03839f8d94e3a)
