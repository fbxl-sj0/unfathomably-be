<!-- Project: Unfathomably; file: emoji-pack-transactions.md.
Purpose: Explain local emoji import recovery and its operational boundaries.
Does not replace HA deployment or media replication qualification. -->

# Emoji pack import recovery

Emoji imports stage and validate the archive before changing an active pack.
New packs become visible as a complete directory. Replacements publish complete
asset files first and publish `pack.json` last. Historical and unlisted files
are not automatically deleted: another post or an operator may still use them.

Local pack readers and writers share a root lock. File edits reload the current
manifest under that lock, preventing a stale editor from losing another edit.
Emoji cache reloads also retire removed entries without emptying the whole cache.

## Private recovery storage

By default, journals and backup files live in
`.unfathomably-emoji-transactions` outside the configured static directory.
An operator may select a private directory with:

```elixir
config :pleroma, :emoji,
  pack_transaction_dir: "/var/lib/pleroma/emoji-transactions"
```

The application user needs read/write access. Do not expose this directory
through the web server or replicate it between application nodes. Each journal
records its owning host, VM boot, process and publication file identities.

Pack access attempts recovery before using that pack. Emoji startup/reload and
a ten-minute maintenance pass also attempt recovery. A pass visits at most
twenty pack groups and advances its cursor even when a group cannot be repaired,
so one conflicting journal cannot permanently starve other packs.

Recovery verifies all required backups before beginning a rollback. If recorded
files no longer match, it retains the journal and reports an error instead of
overwriting intervening work. Investigate that error; do not blindly erase the
journal or its backup files. A backup that has been manually modified is no
longer trustworthy recovery input.

## High-availability boundaries

The coordinator serializes APIs on one BEAM node only. It is not a distributed
filesystem lock. The reserved `.unfathomably-pack-*` candidate names must be
excluded from media synchronization and from user-visible pack catalogues.
Qualify concurrent writes, cache reloads and replication on both application
nodes before deploying this workflow in HA. Do not infer cross-node safety from
single-node tests.

These checks cover interrupted application processes and ordinary I/O failures.
They do not promise filesystem or power-loss durability beyond the filesystem's
own guarantees, and they do not protect against a privileged local attacker.

<!-- end of emoji-pack-transactions.md -->
