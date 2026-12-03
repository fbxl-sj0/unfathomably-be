<!--
    Project: Unfathomably native peer audit
    File: UPSTREAM_MATRIX_NATIVE_MEDIA_REPLICA_CACHE_BOUNDARIES_2026-10-07.md
    Purpose: Record replica-maintenance and nullable-storage comparisons.
    Responsibilities: Explain native repairs, evidence and unfinished HA scope.
    Excludes: Claiming cluster migration exclusion or a new PostgreSQL KV store.
-->

# Media replica and nullable-storage boundaries

## Pixelfed maintenance lesson

[Pixelfed 3c9a8d2](https://github.com/pixelfed/pixelfed/commit/3c9a8d22fe80de5261636c3f097603ba30a3baa0)
puts periodic cloud migration on one server and excludes overlap. Native cloud
migration is an operator CLI; media replication is a separate Syncthing service
on each BE node. The current native storage, migration and CLI owners were
compared. Disabling one required replica is not an equivalent repair.

The source comparison found that upload staging and retained migration recovery
were not excluded from the live replicas. It also found that replica control
files and version history were accepted as upload/delete paths and migration
entries. These are operational files, not media.

The local storage boundary now reserves `.stfolder`, `.stignore`, `.stversions`
and both Syncthing temporary namespaces. Migration uses the same predicate, so
it skips those files and entire private directories. Existing private staging
and recovery names remain reserved.

`build_scripts/unfathomably-media-sync-ignore.sh` installs the two private-work
exclusions at the beginning of an existing `.stignore`. First-match precedence
means that appending rules after broad allow patterns would not reliably protect
private work. The helper is bounded, idempotent, rejects unsafe roots and ignore
file symlinks, preserves existing rules/ownership/mode and never deletes media.
Run it on each upload-writing replica using the configured absolute media root.
It requires the default `.stfolder` marker; custom-marker setups need their
operator-specific installation procedure.

Keep retained recovery in its own ignored namespace, not Syncthing's temporary
namespace: temporary files have separate automatic cleanup. Syncthing excludes
its own control files and temporary names from synchronization.
[Syncthing synchronization documentation](https://docs.syncthing.net/users/syncing.html#temporary-files),
[Syncthing FAQ](https://docs.syncthing.net/users/faq.html#what-things-are-synced).

Destructive migration from a default-marked replica root now requires
`--delete --allow-replicated-delete`. `--yes` alone does not waive this guard.
Copy-only migration and ordinary unreplicated cleanup retain their existing
behavior. Marker checks use lstat and fail closed on lookup errors. The explicit
acknowledgement does not pause replication or acquire a cluster maintenance
lock. Coordinate every replica before using it.

Pixelfed-equivalent distributed migration scheduling and custom-marker detection
remain open. The safety repairs are not proof of universal HA maintenance locking.

## Fedify nullable-storage lesson

[Fedify c21c7a6](https://github.com/fedify-dev/fedify/commit/c21c7a6f6c1b2cc13c3f82e85b7343498a588017)
stores JSON null rather than SQL NULL in its PostgreSQL key/value store. Its
complete runtime and test patch was read, including TTL, overwrite and listing.
The peer explicitly leaves its compare-and-set followup outside this patch.

Native Cachex is not that PostgreSQL KV implementation. Its provider deliberately
uses nil as a read-through miss, while exists? can distinguish a stored nil from
an absent entry. Native remote failure caching already stores tagged error
tuples, and successful fetched objects are not retained in the failure cache.
Changing nil semantics or adding a new SQL KV table would not transfer the lesson.

The native comparison exercises actual Cachex in production-Courier and
sandbox-owner modes, expiry/recovery, false values, and tagged nullable values.
Actual PostgreSQL object JSON metadata distinguishes a present null property
from an absent property or absent row and permits overwrite in either direction.
No production data or invented KV table is used. This is a contract comparison,
not a new cache-provider runtime fix or proof of peer CAS behavior.

## Qualification and remaining scope

The new BE inventory contains eleven replica-path/migration cases and seven
actual cache/PostgreSQL cases. Two original source behaviors have separate
baseline checks: publishing replica controls and destructive migration without
replica acknowledgement. Retained local storage, migration and CLI regressions
must run alongside the new cases.

The installed Syncthing scanner is qualified separately in an isolated network
namespace with a tiny private media fixture. Check that private work is indexed
before exclusions, excluded afterward, ordinary completed media remains indexed,
operator rules survive and neither source nor recovery content is deleted.
This is not a production multi-peer failure test or a NAS availability test.

Consolidated strict tests/types/lint/builds, dependency/vendor/security gates,
protocol/migration/concurrency checks, B-before-A application deployment and
every accessible authenticated/anonymous page ten-minute browser/backend soak
remain required. Reuse the private source/dependencies/build/database and never
create production test posts or full backup/build copies for this batch.

<!-- End of UPSTREAM_MATRIX_NATIVE_MEDIA_REPLICA_CACHE_BOUNDARIES_2026-10-07.md -->
