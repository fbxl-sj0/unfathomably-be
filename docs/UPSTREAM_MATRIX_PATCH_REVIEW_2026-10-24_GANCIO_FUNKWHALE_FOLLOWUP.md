# Gancio and Funkwhale current-head follow-up - 2026-10-24

## Gancio

Official repository: https://framagit.org/les/gancio
Current head observed: `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f` (2026-10-22; changelog-only).

Reviewed source changes in the head window:

- `091f3b6754115b86c3b949153adaf233c2052f46` adds lexical root-boundary checking before resolving a user-supplied relative path for local image copies.
- `39df056da13810450ef2a212ae7444ccf452dccf` corrects Sequelize inverse-association metadata for AP users, events, resources, and keys.
- `434a29eefeeafa50372834b50d437116d90042a1` copies local event images and thumbnails when cloning an event, while reusing the safe path helper.

The local event discovery path extracts remote image references and renders them through the media proxy; it does not copy a client-provided filesystem path. Local media migration derives paths below its configured root and includes root-boundary handling. The AP-user association correction is specific to Sequelize's inverse-association configuration and has no direct Ecto analogue in the inspected event/object path. The event-image clone helper also has no matching local-file-copy operation to harden or repair. No source port is justified. The clone-image workflow remains a possible product feature, not a safe automatic commit port.

## Funkwhale

Official repository: https://dev.funkwhale.audio/funkwhale/funkwhale
Current head observed: `69b1926972a9719940a3523f44ad521bb2ff7911` (2026-10-22; translation-only).

The previously open scope-validation candidate is commit
`cf59a66aec5071d6fbc7a2fd379792f84e3b8b62`. Funkwhale validates app scopes
against per-user permissions and includes a migration that deletes some
existing non-admin registrations. The local equivalent is already enforced at
both app registration (`AppController` -> `Scopes.validate_user_scopes/2`) and
token issuance (`Token.create/3`); admin descendants are limited to active
admins/moderators. Funkwhale's destructive cleanup migration is not copied:
there is no local inventory demonstrating invalid existing registrations,
and ordinary token scopes here represent user consent rather than Funkwhale's
permission-derived scope catalog.

Disposition: scope-validation behavior already present; migration not
applicable. No source or changelog change is justified.

## Limits

This is a scoped review of the identified runtime commits, not an exhaustive
review of either repository's history. The current-head corpus remains at a
provisional maximum of 40/53 until exact ref-to-receipt joins against the
selected CSV are reconciled. No tests or deployments were run.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_GANCIO_FUNKWHALE_FOLLOWUP.md -->
## Frozen-corpus count reconciliation

The earlier `40/53` provisional count is superseded. The latest exact joined checkpoint is `47/53`. This supplemental current-head review remains outside the exact count until it is joined against the frozen CSV; the CSV was not changed in this pass.
