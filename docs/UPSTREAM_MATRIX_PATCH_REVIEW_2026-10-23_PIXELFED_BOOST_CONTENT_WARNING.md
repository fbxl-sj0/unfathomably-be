# Pixelfed boost content warning revalidation

## Upstream behavior

Pixelfed commit ed699ff35974e1619f0479a76ea6d53dfd38638e lifts the original post sensitive flag and spoiler text when a boost is rendered through the flattened compatibility envelope. Its full diff SHA256 is f00527a9899052b1c98e2d15ed06f49374bab2b1382007070ace2215dfe83676.

The original audience and visibility checks remain separate. Copying warning metadata does not grant access to the original post or its media.

## Backend implementation and qualification

The canonical StatusView preserves the original sensitive and spoiler_text fields on both the flattened outer response and nested reblog status.

- lib/pleroma/web/mastodon_api/views/status_view.ex SHA256 2916159c252a04461b89bddc65cf679d5463e286a23e86b633178dba863b73b0
- test/pleroma/web/mastodon_api/views/status_view_test.exs SHA256 6d6d8ef2b252ad73e7d2b4d6d301eaae10d4e87edfc284cbfbcf2dc85c3fbce
- Test status_view_test.exs:1087 passed 1 of 1 selected cases; 56 were excluded; exit code 0 and phase complete.
- The isolated current-source capture has 3,603 files. Its source manifest SHA256 is ddfdbb6ea2f041f93f74a8d660d25866ed60932340cfe070bf50bd8d091617e5. Preparation receipt SHA256 is bfbd20d3b6a5324c81ec536f4314f10e68d519019a328b06767bcd908d2a0307.
- The private QA database stopped and the repository guard passed.

The current group cursor scope test was included unchanged at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d.

## Frontend contract

The FE resolves a nested boost to its embedded original before rendering the sensitive overlay. The existing hook and mounted-renderer tests passed 25 of 25 across two focused files. A new mounted test also passes for a flattened boost with reblog set to null: it displays the outer spoiler text and keeps media hidden. No production FE source changed; the new test file is SHA256 6f222fcac1a7f568baf7146c72f9a3a5efb841eb7bc60b6199ac3194758658f7.

All 26 focused FE cases passed under Node 24.16.0. package.json declares a minimum of 26.12.1, so this remains scoped behavior evidence and not strict FE qualification.

## Disposition and release limits

The current underlying ledger row is updated to native_boost_content_warning_policy_current_source_scoped_qualified_release_pending. The retained 1,412-row owner crosswalk records this exact SHA as native_boost_warning_workflows_qualified_closed. This revalidation therefore does not decrement the maintained 206-open snapshot or the current 1,404 dispositioned / 8 open-revalidation view.

Full BE and FE qualification, browser checks, immutable artifact creation, and social-b then social-a rollout remain pending. This receipt covers the focused current-source behavior only.

Qualification receipt: E:\codex-state\unfathomably-be-pixelfed-cw-qa-20261023T202053Z\pixelfed-boost-warning-qualification.json
Qualification receipt SHA256: 335cab77c7ed479987c882e138ebbccbf5c0b32e69960a95bcb3745284db521a
