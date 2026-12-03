# Upstream patch review - Batch BF

Date: 2026-10-23
Scope: Forgejo commit 6da0518d095d2f75cbada58bca11ac8d88a0a1d1.

## Upstream behavior

The official diff factors Forgejo's signing and verification configuration checks into reusable key-family specifications. It validates allowed algorithms and forbids key settings incompatible with asymmetric, symmetric, or HS256-only use. The Codeberg diff is 8,734 bytes and matches the ledger SHA256 b919dad877271d8e899b8d4c104825193c2eabad3d00cdcdbbdd8430aae28783.

## Native surface comparison

Native mail-link tokens use Joken. Pleroma.JWT checks the configured signer at both sign and verify hooks, matches key family to algorithm, rejects recognizable PEM, certificate, and SSH public-key documents when configured as HMAC secrets, and accepts valid non-UTF-8 symmetric secrets. This preserves legitimate configured RSA, PSS, ECDSA, and EdDSA algorithms. ATProto DPoP uses a separate ES256/P-256 key path. The native change follows the peer's key-family constraint without changing interoperable defaults or treating token headers as algorithm authority.

The dependency lock pins Joken 2.7.0. The current source tests directly exercise both hooks, invalid and missing signers, algorithm pinning, secret-free failures, asymmetric material used as HMAC, and valid algorithm/key-family round trips.

## Qualification

Formatting passed. The two current-source JWT contract suites passed 33 tests. The local and r4 source hashes matched before and after the run. The selected shared group-cursor test was included in the full source capture at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d.

| File | SHA256 |
| --- | --- |
| lib/pleroma/jwt.ex | d1d235563f161e5e8b286da36827e9027b8f1385b79ec2555dd1eefe2b76009b |
| test/pleroma/jwt_signer_contract_test.exs | 6181a5f19a718448643bef8d84727da5de1bc22bd010509f850a1208e1631d2d |
| test/pleroma/jwt_key_material_encoding_test.exs | 652f441e538b2c07e172f06761dfb337d778c60b3f7e4ce7d8ba15bd51f1e3f5 |
| test/test_helper.exs | 5e3ee7537f2036b382510d34fb220976acbeb94377b81f2bda3990e12dc818e2 |
| mix.exs | 79588fefe5a87aaeeffec91982ada8ce6256051d960686fc4d6efe871c3e71c6 |
| mix.lock | 119e8bbb809e71c380615876d1f1c5f546d292ceae1a90a355939584dee3e9d7 |
| test/pleroma/web/mastodon_api/controllers/group_cursor_scope_test.exs | 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d |

The isolated runner used PostgreSQL 16, one CPU, OTP 29.0.3 and Elixir/Mix 1.20.1. The project pins OTP 29.1.1. Existing receiver-worker compiler warnings and absent optional timezone data appeared in the run; this was not a warnings-as-errors or full-suite run. The test container exited and was removed, the isolated database remained ready, and all seven pinned file hashes matched after execution. Formatter log SHA256 442785211169f09b7c4644f7d2b4a047b1035fa5bbacdfd6fa44e60a2b3e524e. Test log SHA256 5b96db3fc8709e01c4b7da226518ba2fed0fc275c94841b19b9aa0feef27bafc. Receipt SHA256 06de03ea72946af897565406dadbba5d14bb77c386716f71f2ed762da45415ef.

The latest full BE suite remains non-green with 19 failures. FE strict dependency and browser qualification remain open. This is scoped qualification only; global release qualification, changelog synchronization, cross-node HA, and social-b then social-a rollout remain pending.

Disposition: native_jwt_key_family_current_source_scoped_qualified_release_pending.
