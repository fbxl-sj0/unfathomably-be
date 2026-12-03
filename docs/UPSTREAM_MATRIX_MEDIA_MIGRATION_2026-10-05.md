# Native media migration and verified reuse

Primary comparisons:

- Pixelfed `3b758dfeacf3f1646fdcfae088462e5f2f828737`: nested media directories
  must not be confused with user-owned import roots during cleanup.
- Pixelfed `678e56a17950920fdf77df6e2c1608bb39c73d3f`: preserve sources until
  acknowledgement and keep failed work retryable.
- Pixelfed `94b2b6fd714c7ad427e88d56a358c9d2f220c82d`: verify existing
  destinations instead of accepting mere presence.
- Pixelfed `a311652f19fe6dde8ddc4f827b52474d774665aa`: original upload hashes
  need not describe optimized bytes; compare actual transfer contents.

## Native findings

The legacy upload migration selected one file per directory and `--delete`
recursively removed that entire directory, including untransferred siblings.
Enumeration missed modern hash shards, failures counted as successful uploads and
runtime backend selection changed before completion.

The replacement separates CLI/backend handling from filesystem lifecycle. It
streams every regular leaf, bounds workers, preserves failed sources and reports
incomplete work. No media directory is recursively deleted. Acknowledged source
cleanup captures the actual file in a protected recovery directory and checks
its identity and current SHA-256. Restoration never overwrites a concurrent
replacement. Worker deadlines do not interrupt destructive finalization.

LocalStore already compares complete current bytes on destination collisions.
We retain that stronger contract instead of copying size-only verification.
Verified duplicates now compare directly with the winner rather than creating
another full-sized temporary copy. Missing destinations still use atomic,
fsynced staging and concurrent-writer checks.

These changes do not add cloud-to-cloud migration or a filesystem sandbox against
untrusted local users. The configured tree must remain service/operator-owned.
Destructive HA migration requires coordinated replicas and a quiescent source.
The destination uploader's acknowledgement and original-path read method remain
necessary. No database URLs or public social activities are created by the helper.

## Qualification scope

Private filesystem and CLI controls cover siblings, shards, source changes,
replacement inodes, failure retention, reserved namespaces, symlinks, callback
exceptions/deadlines, unchanged configuration and no-write duplicate reuse.
Existing local publication and concurrency controls remain required. Focused
qualification does not replace the consolidated dependency/security checks,
production HA deployment, actual cloud migration testing or browser soak.

<!-- end of UPSTREAM_MATRIX_MEDIA_MIGRATION_2026-10-05.md -->
