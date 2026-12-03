# Upstream patch review - WordPress ActivityPub OAuth consent

Date: 2026-10-23
Scope: WordPress ActivityPub commit `d5c4a21982450e6c072dc454321128f72d1a442f`.

## Upstream behavior

The official change tightens the OAuth consent screen around the client represented by the submitted authorization request. Its review scope includes safe display of client links, client identity binding, and loopback redirect comparison that ignores only the port while preserving other URI components. The complete official diff is 14,630 bytes and matches SHA256 `b4fef3b3853018fd1b9d14a0e7f2f9cf5c2bcbe6683ee14e4722e9fb16920569`.

Primary source: [WordPress ActivityPub commit](https://github.com/Automattic/wordpress-activitypub/commit/d5c4a21982450e6c072dc454321128f72d1a442f), [complete diff](https://github.com/Automattic/wordpress-activitypub/commit/d5c4a21982450e6c072dc454321128f72d1a442f.diff).

## Native surface comparison

Native consent templates escape client names and do not render the client website link covered by the upstream change. Native callback matching compares raw non-port URI components, including empty query and fragment distinctions. The concrete native defect was a false `force_login` value taking a shortcut around current-token and client-authority checks. The current BE source follows the same checks for absent and false values; its regression cases cover the same client, a different client, out-of-band redirects, and revoked tokens.

## Qualification

The current-source PostgreSQL scope passed 11 consent authority tests. The formatter check passed for the controller, consent test, and shared group-cursor test. The container directly mounted the r4 source snapshot at `/qa/source`; its in-container manifest check passed. The shared test `test/pleroma/web/mastodon_api/controllers/group_cursor_scope_test.exs` was included at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`, matching the current untracked worktree copy. That shared file was not edited.

A separate invocation with `UNFATHOMABLY_QUALIFICATION_REPORT=1` rejected the selected Mix path and is excluded. The accepted run left that variable unset and reported 11 passing tests, followed by the empty exit-time ExUnit run described by `test/test_helper.exs`. The isolated run used PostgreSQL 16, OTP 29.0.3, and Elixir/Mix 1.20.1. The project pins OTP 29.1.1. Existing receiver-worker compiler warnings and missing optional timezone data appeared.

Receipt: `E:\codex-state\unfathomably-be-neodb-scoped-20261023T134733Z-r4\r4-consent-client-authority-qualification-receipt.json`, SHA256 `a82e74e01ed17af3f63f98eff2d91baf80c1363b542d6b32d1c4b5f0c30d82c5`. Focused test log SHA256 `f948f31b9e053beef708b7471703c14841a5cb74c974e4371f32b39bf00b2719`; formatter log SHA256 `802354eb9cb20f3bbc96bb38fe535035379201a861e1572f336cf889ee5349b5`.

The latest full BE suite remains non-green with 19 failures and 107 excluded, and FE strict dependency/browser qualification remains open. This is scoped qualification only. Global release qualification, changelog synchronization, cross-node HA, and social-b then social-a deployment remain pending. No product source, changelog, build artifact, or live node changed during this qualification.

Disposition: `native_oauth_consent_client_authority_current_source_scoped_qualified_release_pending`.