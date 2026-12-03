# Upstream matrix patch review: Batch 39

Date: 2026-10-19

## WordPress ActivityPub shared-inbox Delete

- Upstream: `Automattic/wordpress-activitypub`
- Commit: `2872691531ea66e04da17c0de16daf772f970bf7`
- Subject: Process deletes delivered to the shared inbox (#3621)
- Primary source: https://github.com/Automattic/wordpress-activitypub/commit/2872691
- Finding: WordPress invokes its Delete handler for shared-inbox deliveries even
  when recipient resolution finds no local account. Its shared hook also needs
  an exactly-once guard because a resolvable delivery can reach both hook paths.
- Local comparison: Unfathomably routes accepted shared-inbox activities to one
  durable global `incoming_ap_doc` job before processing; it does not depend on
  a per-recipient callback to run Delete. The WordPress hook and duplicate-hook
  guard therefore do not map to this ingress architecture.
- Change: Added a focused controller regression proving a verified, Public-only
  Delete with no local recipient is durably queued as shared work and carries no
  recipient identity.
- Disposition: No runtime port. Qualification is pending; no deployment is
  required for this test-only change.
