<!-- Unfathomably uploads.md: Explain operator-owned media migration and
     replicated-root safeguards, not uploader implementation or HA setup. -->
# Managing uploads

{! backend/administration/CLI_tasks/general_cli_task_info.include !}

## Migrate uploads from local to remote storage
<!-- The access contract also applies when migrating existing stored objects. -->
=== "OTP"

    ```sh
     ./bin/pleroma_ctl uploads migrate_local <target_uploader> [option ...]
    ```

=== "From Source"

    ```sh
    mix pleroma.uploads migrate_local <target_uploader> [option ...]
    ```

### Options
- `--delete` - consume each acknowledged local file after checking its current
  contents and identity. Failed or changed files are retained. Directories are
  never recursively deleted.
- `--yes` - acknowledge the `--delete` warning without its five-second delay.
- `--allow-replicated-delete` - explicitly acknowledge deleting files from a
  replicated media root. Requires `--delete`; it is not implied by `--yes`.

The migration scans regular files in UUID directories, legacy flat storage and
modern hash shards. It skips symlinks, incomplete upload stages and protected
recovery directories. Two workers limit pressure on storage. Large S3 migrations
should enable the uploader's `streaming_enabled` setting.

The command does not change the configured uploader or rewrite database URLs.
Configure and test the destination's original-path read method before switching
the instance to it. The same local uploader is rejected. Backends without an
original-path read method are not migration targets.

Run destructive migrations against a quiescent media tree. On HA, coordinate both
nodes and pause replication before using `--delete`. Keep normal backups; leaving
out `--delete` is the recommended first pass. Failures are counted separately and
make the command unsuccessful rather than falsely reporting every file uploaded.
Roots containing the default Syncthing `.stfolder` marker reject destructive
migration unless `--allow-replicated-delete` is also supplied. This acknowledgement
does not pause replication, switch uploaders or acquire a cluster maintenance
lock. Custom marker configurations still require the same operator coordination.

The migration skips replica control files, version directories and Syncthing's
temporary namespaces. Install the private-work exclusions on every upload-writing
replica before a rolling upgrade:

```sh
bash build_scripts/unfathomably-media-sync-ignore.sh /var/lib/pleroma/uploads
```

Use the actual configured media root. The helper requires the default marker,
preserves existing ignore rules and can check without writing with `--check`.
It excludes incomplete `.unfathomably-upload-*` files and protected
`.unfathomably-migration-*` recovery directories without deleting them or ignoring
completed media. Do not put retained recovery data in Syncthing's temporary
namespace, which has its own expiry cleanup.

Source cleanup captures a file in a protected
`.unfathomably-migration-<random>/original-filename` directory beside its original
path. It checks actual bytes, not a pre-optimization upload hash. Changed sources
are restored without overwriting replacements. On interruption or an occupied
original name, the private copy remains for recovery. Stop the migration, verify
the destination and restore that retained file only when its original path is
free. Never recursively purge recovery directories as abandoned upload stages.

A list of available uploaders can be seen in [Configuration Cheat Sheet](../../configuration/cheatsheet.md#pleromaupload)

## Media access and cleanup

Uploaded media is **public by possession of its URL**, not protected by the
audience of the post referencing it. Moving a post from public to followers-only
or direct visibility does not revoke an existing media URL. A proxy does not add
viewer authorization, and the S3 uploader uses public-read object ACLs. Do not
use either feature to promise confidential or retroactively revocable files.
Previously delivered files may also remain in browsers, caches and remote peers.

Attachment cleanup is storage maintenance, not an access-control mechanism.
It protects active shared references, edit history, profiles, scheduled posts,
book shelves and retained reports before removing owned files. Tombstones are
not restorable category records and do not retain an active post's attachments.
One failed deletion must not skip later eligible files, but metadata is retained
until every eligible storage deletion succeeds. Retries tolerate already-missing
files below an available local media root. A missing or inaccessible configured
root remains a failure; do not turn a storage outage into successful cleanup.
Local upload records sharing a storage key, including generated display-name
queries and retained old public-base aliases, protect the shared file. Alias
discovery is restricted to local upload actors/types with a bounded result set;
exceeding that bound retains the batch for inspection rather than deleting it.

<!-- End of uploads.md -->
