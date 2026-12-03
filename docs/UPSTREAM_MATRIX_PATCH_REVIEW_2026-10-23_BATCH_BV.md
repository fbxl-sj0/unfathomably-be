# Current-patch adoption: block synchronization migration

## Scope

The existing block-synchronization schema is adopted into the current matrix-patch workstream. It is not part of the separate historical 1,412-row upstream ledger and does not create another matrix platform lane.

## Existing implementation

Migration `20261017213000_create_block_synchronization_states.exs` creates `block_synchronization_states` with a composite `(source_id, target_id)` primary key. Both UUID columns reference users with cascading deletion. Each row stores a non-null UUID revision and microsecond `changed_at` timestamp, with indexes on `target_id` and `changed_at`.

The state is needed to retain a revision for a source-target pair even when an Undo removes the corresponding block row. The migration itself does not backfill block data, enable disclosure, or turn synchronization on. The feature remains default-off and peer-consented, as already recorded in the BE changelog.

## Operational boundary

This receipt adopts the migration as current-patch work and records its purpose; it does not execute or inspect the live database migration. The active migration guardian remains the owner of live execution and timeout controls. No guardian, supervisor, timeout, or database state was changed here.

<!-- end of BATCH_BV.md -->
