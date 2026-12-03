<!-- Unfathomably: UPSTREAM_MATRIX_NODEBB_2026-10-02.md
     Records frozen-window NodeBB patch dispositions and concrete local repairs.
     This is not a claim that the complete matrix audit or browser soak is done. -->

# NodeBB patch review and local repairs, 2026-10-02

## Scope and accounting

The frozen matrix window is 2026-09-22T13:59:07Z inclusive to
2026-10-01T00:00:00Z exclusive, using committer timestamps. All 28 remaining
NodeBB patches were read in full, including the previously truncated moderation
controller section. Together with nine previously retained reviews, all 37
captured NodeBB commits now have patch-level review evidence.

This batch closes 25 dispositions and leaves three explicitly open. The window
ledger advances from 81 to 109 explicit dispositions out of 1,412 captured rows:
81 closed, 28 open, and 1,303 still unreconciled. These are window-ledger counts,
not proof that every maintained branch or the overall matrix goal is complete.

## Implemented local improvements

- Report assignment uses the same configured report-management privilege
  predicate as request authorization. Assignees must be active local staff.
  Missing handles return a client error; ordinary, inactive, remote and
  privilege-revoked accounts cannot receive unusable moderation assignments.
- Privilege configuration fails closed when a role's policy list is missing or
  malformed. Instance-wide moderator permissions remain intentional; NodeBB's
  category and public-chat role model was not copied into our application.
- The generic avatar has no NodeBB-style `itemprop=image` metadata defect.
  Comparing it did reveal a separate recovery defect: failure state previously
  persisted after the image URL changed. Recovery now follows the failed URL
  and preserves the caller's image-failure callback.
- A live legacy ActivityPub actor kept its HTTP identifier while redirecting
  that exact resource to HTTPS. Fetch containment now permits only same-host,
  standard-port upgrades with unchanged path and query and no credentials.
  Actor/document identifier checks, TLS verification, SSRF protections and
  HTTPS downgrade rejection remain in force.

The report changes adapt the permission-coherence lesson from NodeBB
[`08f6f05425f8`](https://github.com/NodeBB/NodeBB/commit/08f6f05425f8afa2c4977937f511d9f1b02e2050)
and part of
[`b9121aab96df`](https://github.com/NodeBB/NodeBB/commit/b9121aab96dfd7ddb8372c8961e85a574130467a).
The actor singleton-tag repair in
[`770037e9b8a1`](https://github.com/NodeBB/NodeBB/commit/770037e9b8a1812ade84f8b8d9f3d6a119bdd858)
was already covered by `ActivityPub.actor_emojis/1` using `List.wrap/1`.

## Reviewed changes without a shared concrete defect

- Seven dependency-only commits bump NodeBB plugins or themes we do not use.
  Their diffs do not constitute review of the underlying plugin source.
- The intermediate Nodemailer `.services` import was reverted by the later
  service import patch. Our Swoosh/Mua mail stack has no equivalent import.
- Benchpress row bindings, Sass/rtlcss ordering, plugin admin maps and category
  translation tokens depend on different local interfaces. Remote actor names
  remain user content, not translation keys or capitalization targets.
- Public-room name-based ACL groups and NodeBB's dynamic Mongo-style PostgreSQL
  object/zset conversion are not our chat or database storage models. This does
  not prove every local permission path or upgrade index is correct.
- Structured ActivityPub attachments do not use NodeBB's Markdown upload-path
  dimension-suffix parser. The whitespace-only messaging patch changes no
  behavior. Pruning a NodeBB `errors:404` counter does not justify deleting our
  federation diagnostics.
- Typed frontend grouped notifications already render `total_count` and plural
  participants. NodeBB plugin merge IDs are not our notification wire contract.

Every SHA and its individual disposition are retained in
`UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`; immutable patches are retained in the
private `origin-upgrade-20261002` qualification checkpoint.

## Still open

- Assess tag-rename normalization and canonical no-op behavior against any
  corresponding local tag-management workflow (`d5376a0e9dc8`).
- Finish the independent report detail/list/count/notification permission
  comparison; this batch repairs assignment, not every report path
  (`b9121aab96df`).
- Compare report notification audiences with local access rules while
  preserving intended instance-wide moderator roles (`97de7b82293b`).

## Qualification boundaries

The narrow HTTPS-upgrade repair passed 83 affected tests, formatting,
warning-as-error compilation and scoped lint comparison with no new findings.
Its existing lint baseline was not clean. The combined fetch/report/follow
regression selection passed 140 tests; the original report implementation
failed seven of the eight new access/lookup cases. Avatar component tests passed
all six cases, and targeted frontend ESLint passed with zero warnings.

Full clean repository lint, dependency/vendored-security qualification and the
final every-page ten-minute browser/backend soak remain separate outstanding
gates. Deployment and post-start evidence belong to the private HA checkpoint;
this document does not claim a completed production soak in advance.

<!-- End of UPSTREAM_MATRIX_NODEBB_2026-10-02.md -->
