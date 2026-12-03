# PieFed current-head patch review follow-up

Date: 2026-10-22

## Reviewed source

- Project: PieFed (`rimu/pyfedi`)
- Commit: `be8dac4cbd613f1371202386dfaa9b59c3bdc1cb`
- Title: `api: fix uptime`
- Patch source: the commit's official `.patch` endpoint on Codeberg

The web API views for this commit were unavailable during the initial pass. The
official patch endpoint returned the complete change, so the commit is now
reviewed rather than left unresolved.

## Patch findings and local disposition

1. Expiration parsing now ignores a present-but-empty `expires` value. The
   Unfathomably BE has typed ActivityPub expiry fields and a separate scheduled
   activity-expiration path that casts `expires_at` before enqueueing work. The
   PieFed guard does not establish an equivalent malformed-input defect in
   either local path, so no behavior change is justified by this commit alone.
2. Reply mention suppression avoids constructing SQL `IN` clauses when the
   recipient ID list is empty. Local equivalents use Ecto `in` predicates, not
   string-built SQL tuples; the collection visibility path also handles empty
   reference lists explicitly. The Python/SQL syntax failure therefore does
   not transfer to this implementation.
3. API chooser uptime values are normalized to strings. The BE source has no
   uptime field or corresponding chooser API, so there is no local response to
   normalize.
4. Nullable all-time uptime is normalized in maintenance output. There is no
   corresponding local uptime statistic or maintenance field.
5. Emoji substitution catches a `KeyError` from a mutable mapping lookup. The
   local emoji formatter uses its own formatter/substitution path and does not
   perform that lookup at the replacement point; the cited race is not present
   in the corresponding implementation.

## Result

Reviewed all five changes at the exact commit SHA. None maps to a demonstrated
local defect, so this commit requires no BE or FE code change. No tests,
builds, migrations, or deployments were run for this documentation-only audit
receipt.

The brief Proxmox1/Proxmox2 interruption reported on 2026-10-22 is operational
context for a future timestamped server-log review; this source audit does not
attribute any application behavior to that interruption.
