# ConfigDB encryption at rest

Erlang term serialization is not encryption. The optional encrypted format uses Plug.Crypto authenticated encryption with ConfigDB-specific key derivation. It protects stored settings and database-only backups, not an administrator who can execute code or a DBA who can replace entire rows.

## External keys

Generate 32 random bytes on a trusted administrative host and encode them as canonical unpadded base64url (43 characters). Store the result in the protected UNFATHOMABLY_CONFIGDB_KEY environment of every application and maintenance process. Use the same key on all HA nodes. Never put it in ConfigDB, FE bundles, source control, command transcripts or database backups. Keep a separate secure recovery copy.

## Reader-first HA activation

1. Deploy the encryption-capable backend to every node.
2. Install the same external key everywhere, leaving UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES unset. Roll every reader normally.
3. Confirm all application and maintenance processes have the key. Reader-only mode still writes legacy values.
4. Set UNFATHOMABLY_CONFIGDB_ENCRYPT_WRITES=true and roll nodes normally. New and edited values now use ciphertext.
5. Run MIX_ENV=prod mix pleroma.configdb_encryption rewrite once with the same protected environment. OTP releases use bin/pleroma_ctl configdb_encryption rewrite.

The rewrite locks identities and handles one decoded row at a time in a transaction. Failures roll back the entire operation. Logical settings and edit timestamps are unchanged. Existing database backups are not retroactively encrypted.

## Rotation

1. Keep the old primary key and install the new key in UNFATHOMABLY_CONFIGDB_PREVIOUS_KEYS on every reader first.
2. Roll every reader, then switch the primary to the new key with the old key in the previous-key list. Every node can read both generations.
3. Rewrite using the new primary and confirm normal startup on all readers before retiring the old key.
4. Preserve old keys separately for database backups that still require them.

Previous keys are a comma-separated list of at most three canonical base64url keys. Malformed keys, missing decryption keys, tampered values, unknown envelopes and excessive sizes fail closed. Never strip an envelope to recover failed settings.

## Recovery and rollback

Before encrypted writes, ordinary rollback is unchanged. After activation, every backend must understand the format and possess its key. Restore the last encryption-capable release, not an older binary. Turning off encrypted writes does not decrypt existing rows. Restore missing keys from their separate secure backup. The master key cannot be recovered from the SQL database. Do not delete it when restoring or reverting a container.

<!-- end of configdb-encryption.md -->
