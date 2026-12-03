<!-- Project: Unfathomably upstream audit. File: UPSTREAM_MATRIX_PUBLIC_AUDIENCE_WITHDRAWAL_2026-10-06.md.
Purpose: Record the privacy transition repair and its qualification limits.
Responsibilities: Peer lesson, native source contracts and executable evidence.
This document does not claim deployed code or complete release qualification. -->

# Public audience withdrawal: native comparison

Discourse commit `c02ca7b231a478cecaa514cca7913fbb90a7b0ae` unpublishes an ActivityPub page when its source topic becomes private. The transferable lesson is to revoke derived public artifacts, not just change an attribute on the source.

The native updater previously preserved `to` and `cc` even on an authorized, newer object Update that explicitly withdrew both public recipient lists. Older Create envelopes, scrubbed HTML and serialized publication jobs could therefore outlive the requested access change.

## Implemented contracts

- Both audience fields must be explicit and well shaped before an ordinary status Update can withdraw its public grant. Missing or malformed fields do not silently privatize an object.
- An access withdrawal advances the accepted protocol timestamp under the existing object row lock. Older representations cannot overwrite it; ordinary edits cannot infer re-publication.
- Author-owned canonical and legacy Create envelopes receive current recipients and embedded objects in the same Repo transaction. Pending per-inbox jobs are cancelled; already-executing deliveries are left alone.
- HTML caches are invalidated under Create IDs, including aliases. Standard updates request the existing post-commit cache refresh; non-public refreshed objects request external search removal.
- Late serialized Create and status Update jobs recheck the current database object. Public grants in native/blind audiences, embedded IDs and embedded objects cannot bypass withdrawal.
- Actor-profile Updates keep their active, actor-bound path. Deletes, legitimate restricted publication and ordinary public publication retain their existing behavior.
- Merge-based native persistence clears stale hidden/public grants through the common updater boundary. Broad custom-object matrix qualification remains pending.

## Executable evidence

- `green-fixed4`: 69 tests passed, consisting of 39 new regressions and 30 existing updater/publisher cases.
- Format, format-check, warnings-as-errors compilation and 70 strict checks on seven files passed with no lint issues.
- Anonymous Mastodon status, static notice and ActivityPub object requests first return 200, then stop returning the withdrawn content. Direct intended-recipient visibility remains valid.
- Replacing only the updater, side-effect and publisher owners with their original versions fails 24 of the same 39 regressions. The new helper, HTML API and corrected fixtures remain constant. All final failures are behavioral assertions, not broken fixture execution.
- Nine qualified source/fixture identities were restored to the reused isolated QA tree, with a warnings-as-errors compile and stopped private PostgreSQL.
- Detailed state evidence: `native-111-qualification.json`, `native-111-final-format-import-fixed4.json` and `native-111-restore-results/restored-source-guard.log`.

## Boundaries and remaining work

This is a scoped implementation and proof, not a production deployment. Ordinary Mastodon local status editing still preserves original visibility; this batch does not add a visibility-change UI or reproduce Discourse category management. It cannot recall bytes already delivered, downloaded attachments or copies retained by another server.

The existing Update validators remain the authorization boundary; the new helper must only run after those checks. The test publisher is in-process, so it does not prove real inbox signatures or remote server behavior. External search removal is wired but its actual remote index outcome is not proved here.

Full pipeline rollback, cross-node cache convergence, historical repair, native-world/bridge audience behavior and consolidated release/matrix/browser gates remain required. Fedify personal-inbox signer isolation and Pixelfed block synchronization are separate, still-open assessments.

## Resource discipline

Reused the existing private QA tree, dependency cache, build cache and PostgreSQL data directory. Three immutable source-read indexes supply preimages: no additional raw preimage copies, full backups or build trees were created. No production posts, follows, reactions, DMs, accounts or tokens were created.

<!-- end of UPSTREAM_MATRIX_PUBLIC_AUDIENCE_WITHDRAWAL_2026-10-06.md -->
