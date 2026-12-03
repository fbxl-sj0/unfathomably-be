# Bonfire app seven-day matrix review

## Scope and disposition

Reviewed the exact matrix window from 2026-10-16 18:36:04 UTC through 2026-10-23 18:36:04 UTC. The official `bonfire-networks/bonfire-app` API returned 35 commits, ending at `f4ca45e269a9`. The later 2026-10-24 head/receipt (`72e45a2c5e8602552b8d807479b7a34fd401e999`) is outside this CSV window and was left untouched. The matrix CSV was not edited.

No additional BE or FE patch was warranted from this window:

- Bonfire's SKOS `narrower` ActivityPub term is already mapped by the current BE vocabulary handling; adding a duplicate alias would not improve interoperability.
- Bonfire's nginx upload location sets `sandbox; default-src 'none'; style-src 'unsafe-inline'`. The BE uploaded-media response already applies the same restrictive CSP in `lib/pleroma/web/plugs/uploaded_media.ex`; no duplicate server rule is needed.
- Bonfire's PostgreSQL tuner and `config_file` separation are for its bundled PostgreSQL container. Unfathomably's database is managed separately, so copying those container settings into application config would be unsafe and out of scope.
- Bonfire's `stop_grace_period: 42s` compensates for Docker's short container stop default and Bonfire's sequential Oban/HTTP shutdown. The BE release service is systemd-managed, not the Bonfire app container; this directive is not directly portable and the reviewed window provides no evidence of our release being killed during shutdown.
- Bonfire's upload bind-mount path follows its own `/frontend/data/uploads` layout. It does not describe Unfathomably's media layout.
- The ValueFlows/coordination config, `valid_contexts` setting, locale updates, and flavour configuration are specific to Bonfire extensions. They add no wire-level capability that can be safely transplanted as configuration.
- `lib/mix/mixer.ex` strips ExUnit line suffixes from test globs in Bonfire's custom test runner. That is test-tooling-specific; our Windows test-runtime limitation is different and this patch does not fix it.
- The test commit comments out Bonfire's experimental YugabyteDB CI lane. This is not a production behavior change to adopt.
- Remaining changes are dependency locks, release/version/changelog metadata, translations, CI/release workflows, generated docs, and Bonfire-specific theme/setup helpers.

No backend or frontend tests were run because no source patch was made. No deployment was performed. No changelog entry is appropriate for a review-only receipt.

## Commits reviewed

All 35 commits returned by the official API for the stated window:

`f4ca45e269a9`, `9edc28a15a20`, `3b1a00992a80`, `9b889b9e38fc`, `2cebda01f250`, `e78d815a99e2`, `8dc01c5b3f75`, `cd5608a013b3`, `8fd45ef78c27`, `83910578d155`, `3a4224346882`, `cafbb23cffbe`, `2e567a0681fd`, `14bfc41f7848`, `8f4159527f57`, `b76a51b8fbc8`, `3b1b4f2ffead`, `e507c90fe21b`, `f555ddd97822`, `76b19c84ebef`, `1656458f9bf2`, `30ede37d5fae`, `093afca8984b`, `7bea2f70f943`, `3fe3cddf367e`, `9ecfbf93cfdd`, `dd22a0f791a6`, `83e542af20d7`, `dac1c79b8ef2`, `58894a77f219`, `3f4c93accffa`, `6a381e463abc`, `e9d82d012a65`, `ba7489ac850d`, `0ef8a07b7cbc`.

Evidence: GitHub compare `https://api.github.com/repos/bonfire-networks/bonfire-app/compare/61a5b4f84dcd...f4ca45e269a9`; selected commit patches for `30ede37d5fae` and `8fd45ef78c27`; individual file review for `cd5608a013b3`; local BE CSP search confirming the existing uploaded-media sandbox header.