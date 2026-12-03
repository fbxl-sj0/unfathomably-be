# Upstream Matrix Patch Review: Takahē and Funkwhale

## Takahē current head

Official commit: [d45f22c9c2f5e4feec9f9692c36b8385d51ec981](https://github.com/jointakahe/takahe/commit/d45f22c9c2f5e4feec9f9692c36b8385d51ec981).

The latest commit changes `requirements.txt` markers so `pylibmc` is not
installed on Windows and `python-memcached` is used there, and adds `venv/` to
`.gitignore`. This is build-environment portability, not ActivityPub or user
workflow behavior. Unfathomably's BE is Elixir and the FE has no equivalent
dependency surface; no port is appropriate.

## Funkwhale current head and seven-day slice

The official GitLab v4 repository API for
`funkwhale/funkwhale`, ref `develop`, returned head
`5a324385ba0007e262ee982b742004908f68d4b0` (2026-10-18). Its diff changes only
`front/src/locales/fa_IR.json`, so the current head is a translation update.

The Oct. 13-20 slice contains four commits, all diff-inspected:

- `5a324385ba0007e262ee982b742004908f68d4b0`: Persian translation only.
- `cbf9c8d8c083298cede4aca8856b5075879fb6c7`: moves the already-released
  share-link note from the fragment changelog into `CHANGELOG.md`; no runtime
  change.
- `f10a9e72e7b074a4be3e6d407118a04b3d5859f2`: bumps Funkwhale API and schema
  versions from 2.0.11 to 2.0.12; no behavior change in the inspected diff.
- `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62`: validates requested OAuth
  application scopes against the registering user's permissions and adds a
  migration that deletes existing non-superuser applications whose scope
  string contains `instance` or `reports`.

The scope-validation idea is security-relevant, but a direct port is not yet
justified. Unfathomably's `/api/v1/apps` controller passes normalized scopes to
`PublicAppRegistration`; that is not enough evidence by itself to establish
whether privileged scopes are rejected at app creation, authorization, or
token use. Funkwhale's substring-based deletion migration is also too broad to
copy safely. The next step is to trace the local app-registration, consent,
token-issuance, and scope-enforcement path, then add a narrow regression only
if a concrete authorization gap remains.

## Progress

- Two additional current-head identities now have exact dispositions.
- Funkwhale's four-commit October 13-20 window is fully dispositioned.
- No BE/FE source or changelog changes were warranted by these patches.
- No deployment or BE integration test was performed in this review batch.

### Local OAuth scope comparison

The local BE already has `Scopes.validate_user_scopes/2`, and
`Token.create/3` rechecks administrative scopes against the current user.
`test/pleroma/web/o_auth/admin_scope_permissions_test.exs` covers ordinary and
anonymous users, inactive administrators, moderators, and active
administrators, including denial at token creation for a non-admin. This
provides the relevant security boundary without requiring app registration to
delete or reject otherwise harmless client metadata.

Disposition: already protected at token issuance; no runtime port or data
migration. Preserve OAuth app compatibility and do not copy Funkwhale's
substring-based destructive cleanup. These existing tests were inspected but
not run in this batch; the known Windows native dependency blocker still
prevents BE ExUnit qualification here.
