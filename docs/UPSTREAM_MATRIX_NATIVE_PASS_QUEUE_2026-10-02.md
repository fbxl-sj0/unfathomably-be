# Unfathomably retained native comparison queue

Checkpoint: native-api-ui-383. Overall goal active and incomplete.

Original 1,250: 920 closed/consolidated, 330 retained. Entire ledger: 1412 rows, 1039 closed and 373 open (193 assessment, 180 qualification). Scheduling groups are not duplicate proofs.

## Pass 1: Scope, prerequisites and dependency applicability

2 rows; 0 original targets; 1 scheduling groups.

- Iceshrimp.NET `563bbdf3b4e43d2f9c13bd623bcf9bbe737f5d1a`: [backend/masto-api] Add old bite route as deprecation and bump bite extension version [primary_patch_access_unavailable_open]
- Iceshrimp.NET `926fcde900703d2f747ed92cfef9e9bbf1ba835b`: [backend/emoji-import-service] Don't require MetaVersion to import Misskey emoji zips [primary_patch_access_unavailable_open]

## Pass 2: Familiar native API and frontend behavior

0 rows; 0 original targets; 0 scheduling groups.


## Pass 3: Stateful maintenance, data and workflow comparisons

58 rows; 53 original targets; 55 scheduling groups.

- Fedify `e12efd6328281ae40169d25cc63bfa0a41cdd10c`: Exercise portable tests on Bun and Workers [native_infrastructure_controls_implemented_complete_matrix_page_inventory_open]
- Mastodon `a93d4c87c3750d72346ab861b0f732965d2035e1`: New Crowdin Translations (automated) (#40661) [localized_workflow_message_contract_stage3_open]
- Mastodon `083ac4bef6e6163b64355d40ced04ab390f72344`: New Crowdin Translations (automated) (#40756) [localized_workflow_message_contract_stage3_open]
- WordPress ActivityPub `91f058480f7342d4c2094c4a85033ec3e58df89c`: Bump linkify-it and @wordpress/scripts (#3828) [wordpress_shared_toolchain_owner_contract_stage3_open]
- dokieli `07565d000d2f272b15a1676b5bdff80ca1d1ff63`: nanopub: introduce the annotation, add label [native_annotation_discovery_label_assessment_pending]
- Mastodon `8cf326a4233a819fb48949e899bd210acfc3ef92`: Update dependency @formatjs/unplugin to v1.2.12 (#40660) [formatjs_transitive_owner_contract_stage3_open]
- Mastodon `47d76179227bc2999eefa1cd6221dc073835937b`: Redesign: Rename remaining instances of "direct mentions" to "messages" (#40684) [private_message_workflow_language_comparison_pending]
- WordPress ActivityPub `4678673fa79e56132c84ea61abec72e777e9b942`: open the inspector without the view transition (#3845) [inspector_selection_surface_comparison_pending]
- Bonfire `c8397295990e7d114fe381193b26ee87d8387f0c`: Automated changelog update (#2361) [bonfire_linked_component_implementation_comparison_pending]
- Discourse `ed476c74a12214deaeb21ab129eb194215e97d54`: FIX: Preserve admin user filters when sorting and resetting [admin_filter_sort_native_transition_comparison_pending]
- Pixelfed `71e8a93a71d3b2283fbec1316ade9a9509a930db`: Dedup discover pool with aggregate to satisfy strict group by [bounded_worlds_discovery_diversity_comparison_pending]
- Fedify `498229f469645eb72a126c639469a47e0754c129`: Merge pull request #1047 from sij411/fix/relay-test [federation_matrix_delivery_assertion_comparison_pending]
- dokieli `d470e23e704955b747f96fafebcb76251b070eb7`: Announce published nanopubs to the outbox and inboxes; allow users to register an annotation store or link an outbox from the annotation popup if not already in the WebID [annotation_authorized_publication_workflow_comparison_pending]
- Discourse `a660cd1af6356bda5c90e387e54a2d9d7f005b91`: FIX: Keep the dates of an expired recurring event (#44089) [no_port_recurring_events_not_supported_safe_null_date_rendering]
- Discourse `995155b8c53985ba90f573f98291c0e43bb90b7f`: FEATURE: Add event summaries to markdown endpoints (#44122) [no_port_no_markdown_export_endpoint_or_federation_contract]
- WordPress ActivityPub `7e7ae88c502e8bea384b810c9b5c38662ff4b618`: one snackbar list, css transitions for the drawer (#3844) [single_notice_drawer_native_owner_comparison_pending]
- WordPress ActivityPub `d9b88624579d761d2a7348ed3dd2f0f89f8657a6`: import the router from @wordpress/route directly (#3839) [required_link_runtime_context_native_owner_comparison_pending]
- Discourse `dd9b3011331e81130568211ca925fbbb48201417`: UX: Keep filter reset controls visible to avoid layout shifts [stable_filter_reset_native_workflow_comparison_pending]
- Discourse `6d6919f342da4e2d5415d9a6bd2ac607d3bd4a62`: FEATURE: Support silent, post-linked badge grants through the API (#43911) [quiet_bulk_native_collection_workflow_comparison_pending]
- Discourse `0d7c58e67d04f0192fc11f099e9d2e915ac4a3eb`: UX: Improve admin onboarding topic suggestions (#44080) [native_destination_bound_draft_owner_comparison_open]
- Mastodon `224e68dd39478c79c8308c06eeb1603d36dc8ecf`: Status redesign: Replace icons for status actions (#40655) [native_status_control_consistency_owner_comparison_open]
- XWiki ActivityPub `e82294a08f42c4498be13620a25e0f2f99d8124b`: [Misc] Add a Mastodon federation dev harness [native_matrix_harness_success_owner_comparison_open]
- WordPress ActivityPub `d7ea1855344f7dad963baa54f7284fc3f257bb2c`: warm the feed in the route loader (#3840) [native_route_loader_query_identity_owner_comparison_open]
- Discourse `d8d59f720e4d9a2687a94984ed1c927f1ebd4933`: FEATURE: Allow admins to test CAPTCHA keys (#44178) [native_safe_provider_configuration_test_owner_comparison_open]
- Discourse `ac93ba0c34bf9a682905ce71de70cb6798ca0bc7`: UX: experimental user sidebar nav feature (#44050) [native_larger_bundle_patch_review_open]
- Forgejo `8f0a24a073923b6de5446828833ccb60bb9dfb6b`: feat: make dropdowns dialog-based with various improvements (#14536) [native_larger_bundle_patch_review_open]
- Forgejo `d5bdceeaed65473c5c76ab58c844d52e26b30d6b`: feat: add code suggestion (#13023) [native_larger_bundle_patch_review_open]
- Wanderer `a93566bcd055e5a0a2c2a849cad2f6544fb8f579`: Release v0.21.0 (#1279) [native_release_aggregate_workflow_comparison_pending]
- Pixelfed `4420e5b8030434d490fae692437b5eb258342598`: Make discover hashtag pagination test order deterministic on join-row timestamp [hashtag_pagination_fixture_order_comparison_pending]
- Pixelfed `3c9a8d22fe80de5261636c3f097603ba30a3baa0`: Run cloud media-move scheduled task on one server [native_media_replica_controls_implemented_cluster_migration_assessment_open]
- Discourse `1470aec65a9c9d11489e8c2fead981fc9965b441`: DEV: Security harden image processing by denying child processes (#44007) [native_media_command_bounds_implemented_isolation_assessment_open]
- Pixelfed `c32642e686d1f6765bccb650d687d1c2b8a6a5c4`: Clear place status caches after save to close invalidation race [native_object_actor_policy_stream_following_dependencies_implemented_durable_ha_worlds_open]
- Pixelfed `4ca36ef98573bd21ad40fdae3a5394a58c716cb9`: Cache community guidelines payload, render layout per request [request_layout_cache_boundary_comparison_pending]
- Discourse `1aaea57e757aa86968787a358ed82e2fb7414341`: FIX: Unify artifact rendering and key-value storage availability via shared policy (#43962) [native_shared_media_admission_adopted_parent_policy_comparison_pending]
- Pixelfed `8367fdd76f507319992ceced715b47ed1859f55d`: Merge pull request #7438 from shleeable/dockerVips [native_media_codec_capability_comparison_pending]
- Pixelfed `227174bd626b2d9a766ca03d3b82b539305dfd76`: Merge pull request #7486 from pixelfed/fix/status-delete-legacy-morph-alias-cleanup [native_typed_link_contracts_proved_owner_assessment_open]
- Fedify `40d04aef4365fbe53b44384715dcd9adb2b9ceb9`: Wait for PostgreSQL listener cleanup [no_port_fedify_shared_sql_client_abort_contract_not_used]
- NeoDB `386c79a6812fa235d30ee8c22b6970f98cad3b6d`: fix(catalog): remove deleted and merged items in idx-catchup, fix stale people docs [native_search_reconciliation_implemented_dependency_assessment_open]
- PieFed `6e01dbb25fb45d69e861ddd6d8f500acbf50d07f`: serial downvoter reports [mixed_gallery_creation_export_moderation_comparison_pending]
- Pixelfed `55923d0306b31816ed6036656ab2ea49ade7ec32`: Merge pull request #7555 from pixelfed/staging [mixed_registration_location_cache_media_comparison_pending]
- Discourse `98f1c021d0e956cded5239a5d8a6afe2b9e1b7e7`: SECURITY: Existing category uploads remain publicly accessible after category permissions are restricted [media_visibility_reconciliation_comparison_pending]
- Misskey `3bea204ac550da95af94cc192f1e02bc94b0ddc3`: fix: review fixes for v2026.10.0 (#17987) [visitor_translation_visibility_guard_fixed_remaining_PR_review_open]
- Discourse `5999b62c516770dc32ac60f9aa9a63a81d0a7ed9`: DEV: Replace image_optim with sandboxed optimizer commands (#43938) [media_subprocess_isolation_comparison_pending]
- Mastodon `2b0e8b47fa7909637c822e90ce386491a711ee89`: Status redesign: Media attachments (#40673) [media_lifecycle_workflow_comparison_pending]
- Pixelfed `40829a417b7f06081493bd550aed2d7bb19f1f82`: Merge pull request #7437 from pixelfed/staging [media_capability_dm_merge_comparison_pending]
- Fedify `e6b5abcecaedf6a3f2bdd872c894cedaf37e5b75`: Merge pull request #1182 from dahlia/fep-ef61/retrieve-verify-portable-media [verified_media_fetch_comparison_pending]
- Discourse `c38c82309880eaeeefdd7a0f86a24119ef4018c1`: FEATURE: Change workflow topic tags without intermediate states [tiered_atomic_collection_edit_comparison_pending]
- Fedify `629a3e0d5467b60599a8806e1a7b7141e4247951`: Merge tag '2.2.15' into 2.3-maintenance [verified_document_and_cache_presence_comparison_pending]
- WordPress ActivityPub `7777d6df075ee786e0842da35894741f4a1cf102`: Rework the collection classes and fix what it surfaced (#3527) [collection_lifecycle_cache_relationship_comparison_pending]
- PieFed `449ffac0d9460419963c56d924abba31e5545e73`: gallery posts [ordered_gallery_atomic_media_workflow_comparison_pending]
- NeoDB `27ae9a27d63f50b44eb71ef38ebb93c426707d53`: feat: mix popular fediverse posts into trending statuses [ranked_discovery_visibility_diversity_comparison_pending]
- WordPress ActivityPub `286cd4855fa6b8a364567110e146e80c241dbd2a`: Add a seek endpoint for collections (SWICG Seek Item) (#3549) [visibility_safe_collection_seek_comparison_pending]
- NeoDB `733f82c39ee4e4e58c579847c4beed222b4d9bf7`: feat(catalog): add TheTVDB and link TMDB shows to it [catalogue_provider_identity_and_backfill_comparison_pending]
- Pixelfed `836e526928964d12b744499ffe49e52a9d9da79a`: Merge pull request #7530 from pixelfed/staging [mixed_media_privacy_and_recovery_comparison_pending]
- Mobilizon `1bf5107a027066fddb4117c60fd5850c643ae2fb`: step backwards about upgrade of tz_world (regression to study) + remove picture ref in activitypub (timeout on no-existing media) - #2106 [local_timezone_backend_qualified_media_fixture_assessment_open]
- BookWyrm `ac756ce2775aff455c8e3fcf2fe7239dfafae05f`: Adds problems view [patch_reviewed_catalogue_quality_workflow_assessment_pending]
- Mobilizon `b00757c22341e829270de39673cc4df52e7b1c20`: change timeout to download media [media_transport_budget_assessment_open]
- Lemmy `f1476db8785600db709e6e01df331e00cffbe340`: Remove redundant person_id indexes from smoosh-tables-together migration (#6661) [patch_reviewed_local_index_assessment_pending]

## Pass 4: Cryptographic identity, authorization and trust boundaries

133 rows; 124 original targets; 127 scheduling groups.

- Discourse `0eaa6e3d4bbf0691c27ad4c02ecedc833d3b1be3`: SECURITY: Escape assignment display name in crawler/print topic view (#43971) [static_html_translation_interpolation_comparison_pending]
- Mastodon `0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a`: Lock file maintenance (#40723) [shared_dom_transport_dependency_contract_stage4_open]
- Mastodon `cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d`: Update eslint (non-major) (#40610) [eslint_nonoverlapping_peer_contract_stage4_open]
- Ghost ActivityPub `40c2cfb5d43f53608b7a8678cf86d368acb6651a`: Lock file maintenance (#2196) [pnpm_shared_transitive_owner_contract_stage4_open]
- Bonfire `5cc8ff150adfbc1ebf42eb37b4c2422eb09a00e1`: up [otp_patch_runtime_security_assessment_pending]
- Fedify `1ce0eb80089d25920a30bed8beb34cbe82acfb20`: Tighten relay fixtures and actor assertions [native_relay_fixture_wire_shape_assessment_pending]
- Pixelfed `ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`: Wire up BlockSyncService to InboxPipeline [native_block_lifecycle_repaired_private_block_sync_assessment_open]
- Misskey `ab6d188f6ce2f7b3b8501688a23584e9307cf4f3`: Merge commit from fork [native_remote_actor_refresh_admission_assessment_pending]
- Discourse `888124f3b315122eb63816dd6c50188728d0150b`: SECURITY: Fix XSS in rich editor chat transcript channel link (#44023) [native_html_attribute_interpolation_security_assessment_pending]
- Discourse `8b6dbba12ddee4663a4ec5f3065f88e336d80b13`: FIX: Preserve removed likes when deleting posts from review (#43974) [native_deleted_lookup_mutation_scope_assessment_pending]
- Fedify `2da0aa84342294660d032cb1ae6e6a1efed6222e`: Accept gateway keys of compatible-ID actors [compatible_actor_gateway_key_owner_comparison_pending]
- Discourse `e2f86a44321876bbb9cdad13c362c48d3d77917c`: SECURITY: Restrict group-member sorting by custom user fields to fields visible to the ... (#43984) [private_field_sort_sidechannel_comparison_pending]
- Misskey `4682d44cae0e5d015e78828e30374cf4b9c2c9ca`: fix(backend): Ã£â€šÂ¯Ã£Æ’ÂªÃ£Æ’Æ’Ã£Æ’â€”Ã£Ââ€¹Ã£â€šâ€°Ã¥ÂÅ’Ã£ÂËœÃ£Æ’Å½Ã£Æ’Â¼Ã£Æ’Ë†Ã£â€šâ€™Ã§Â¹Â°Ã£â€šÅ Ã¨Â¿â€Ã£Ââ€”Ã¥â€°Å Ã©â„¢Â¤Ã£Ââ„¢Ã£â€šâ€¹Ã£ÂÂ¨ clippedCount Ã£ÂÅ’Ã¨Â²Â Ã¦â€¢Â°Ã£ÂÂ«Ã£ÂÂªÃ£â€šâ€¹Ã¥â€¢ÂÃ©Â¡Å’Ã£ÂÂ®Ã¤Â¿Â®Ã¦Â­Â£ (#17974) [relationship_counter_affected_rows_comparison_pending]
- Pixelfed `09c02881c4f7c20f320e0ad618a13a78a4450127`: Stop inflating instance status_count with zero-status profiles [outer_join_status_count_comparison_pending]
- Discourse `0f0e70998ca46873e96208412ad9edaa3747d9ea`: FIX: Keep scheduled publish pending when category rejects a tag (#44166) [scheduled_publish_validation_failure_comparison_pending]
- Misskey `c4406f41ebba86700eebcfd016be275339982b11`: Merge commit from fork [multipart_abort_completion_comparison_pending]
- Discourse `dde8bc4fb6200139f5eff7e100b0f3e829d37ab3`: SECURITY: Restrict untrusted oEmbed HTML to allowlisted iframes only [oembed_embed_trust_boundary_comparison_pending]
- Pixelfed `063631a4e0a72049dbc0cb9f3958b29bb611d8fe`: Preserve crawlable opt-out when saving privacy on a private account [privacy_form_omitted_field_native_comparison_pending]
- Pixelfed `0e784dae6b5d555eda1c225a12b3712ea627f621`: Clear resume cursor on forced actor re-sync [forced_refresh_cursor_native_lifecycle_comparison_pending]
- dokieli `c7f7f5ab60eeb9117f4fe643cf377a0956996485`: Publish the nanopub before the annotation and link it from the annotation's activity; rank the outbox above personal storage [canonical_annotation_native_publish_order_comparison_pending]
- Pixelfed `b273484f753240ef60711a28334c22bfdbf4861d`: Dedup story interactions by the stored suffix-stripped url [canonical_wire_lookup_native_dedup_comparison_pending]
- Forgejo `5175a75f49bf83790981bf20d4da391f1e7bbe74`: fix: set Content-Length header when serving package files (#14318) [download_length_native_integrity_comparison_pending]
- Pixelfed `da89fa8aeddcb37e994efd32b4ad96bdedf34480`: Honor admin-saved in-app registration rate limit via config_cache [runtime_registration_limiter_route_comparison_pending]
- Pixelfed `fbf8886c826826bbbd65c872bbe802f20027ea9e`: Fix StoryFetch domain check to strip only a literal www. prefix [exact_host_prefix_native_authority_comparison_pending]
- Discourse `67c4c3c5315ae520157517e105459b0e191b0954`: FIX: Invalidate anonymous /site.json cache when public sidebar sections are made p... (#43954) [public_payload_privacy_invalidation_native_comparison_pending]
- Pixelfed `96fc975eb94c21433d8cb864750f810f6bd1cac4`: Decode HTML entities in display name after purify sanitize [display_name_entity_native_storage_sink_comparison_pending]
- Discourse `74c44fbebe39131151e5eaff480c7ab423a9b807`: FEATURE: Allow a custom email claim for OpenID Connect (#44179) [external_email_claim_no_port_untrusted_email_not_identity]
- Pixelfed `558453ab1833a8aa1e3e8e7ea2f08bc5557c33ee`: Read email verification enforcement from config cache [runtime_email_verification_already_covered_by_config_transfer]
- Pixelfed `07975ff28967647d49867cfbcbeea18eda668c35`: Lowercase onboarding username/email on PostgreSQL [registration_identity_no_port_citext_unique_indexes]
- NeoDB `21f0b6c54f9789c90c493e6efc68c3db7762f0cd`: perf(takahe): batch post and pin lookups when syncing pins [native_featured_snapshot_batch_and_aliases_deployed_closed]
- Bonfire `5bd02b329e19bc59a4b3076f1b35b848fc64313e`: Automated changelog update (#2359) [bonfire_linked_component_window_comparison_pending]
- Pixelfed `4a31960798f8a303043a0a0fcc5364109bec23df`: Reject story comments on expired stories in the API [no_port_no_native_temporary_story_contract_other_expiry_comparisons_open]
- Pixelfed `0316c71a9d62496967036e13110e54a890d7adcf`: Merge pull request #7576 from pixelfed/staging [runtime_capability_truth_and_shared_lock_comparison_pending]
- Pixelfed `0a49fcb9596bb98c02337078abefc15e05028427`: Fall back to defaults when user settings row is missing [embedded_preferences_defaults_and_views_comparison_pending]
- Pixelfed `d8d7133c202ceabfb97400bc3b5cd6cef8cfe85b`: Link user profile atomically and recover orphaned profiles in UserObserver [atomic_protocol_profile_recovery_owner_comparison_pending]
- Discourse `e1433061b98d502e5946aef1f201a4176fb17cce`: SECURITY: Restrict check_username email and user-ID parameters to authorized identity (#43991) [username_email_availability_oracle_comparison_pending]
- Discourse `fbada87188358fd72eb6abdcd2e4f13c921940fc`: PERF: Avoid repeated membership queries in MCP group listings (#44161) [group_authorization_preload_boolean_comparison_pending]
- Bonfire `e62209989dae2c86c45740f63caa7617e56bf88a`: up [notification_thread_linked_component_comparison_pending]
- Pixelfed `b7a038198ea5d6e65343ecc29dbbde7e25114ee0`: Use shared COUNTABLE_STATUS_TYPES for status_count increment and decrement [canonical_worlds_post_count_predicate_comparison_pending]
- Pixelfed `eb727687c1ba40061a7a46af1b028cb89759572f`: Resolve nested source and marker input with dot notation [nested_preferences_cast_and_marker_owner_comparison_pending]
- Mastodon `930b664da58bdf3acb76c88d13462056b04815ed`: Redesign: Allow dismissing announcements panel (#40688) [announcement_dismissal_scope_and_unread_comparison_pending]
- Pixelfed `9fc7c38ebef506bab7ef92f9317a0cbd8d15881e`: Only enable cloud_storage after storage credentials verify [storage_activation_validation_comparison_pending]
- Ghost ActivityPub `7291ab1bbaef427fcedc6c8c77434ca9396d414e`: Restricted Update activities to the actor's own profile (#2218) [native_actor_profile_identity_guard_and_regressions_present_no_port_needed]
- Pixelfed `9959a22d8a7466a2a1b29afe6f4bf3ae8543ca34`: Rate limit and lock out repeated sudo password failures [sensitive_reauthentication_limits_comparison_pending]
- Pixelfed `85076062473bbb127666f826330781ae14d41abd`: Give Nodeinfo crawler its own cooldown columns, separate from delivery backoff [nodeinfo_endpoint_reachability_comparison_pending]
- Pixelfed `465a3d9604dc5eb1e733451bf77252439be6bff8`: Retry import transform on recoverable unique-id violation instead of skipping [transaction_safe_import_identity_conflict_comparison_pending]
- Discourse `f673d157f3937c3358522849160bc4e5f07af9be`: FIX: exclude filtered bot PMs from unread PM count (#44133) [hidden_conversation_unread_parity_comparison_pending]
- NeoDB `61cc6d7169f2b698fc7fb53b9e9a67ca796a5fc1`: fix: drop or refuse remote URIs that do not fit their columns, stop inbox retries on DataError [native_oauth_actor_and_preview_storage_qualified_extended_reference_assessment_open]
- Discourse `8839c5bca34a7292ce7fa627e790d20f1fc0161b`: DEV: Replace legacy admin user list state with tracked properties [admin_permission_reactivity_comparison_pending]
- Bonfire `7d94f44c41a862ccdec5654a63b80d43ee6cf3d8`: up [hex_http_job_and_embedded_dependency_stage4_open]
- Pixelfed `1b89472a5029df1bdfda13a9e09695bb27d11c60`: Merge pull request #7439 from pixelfed/dev [admin_dashboard_captcha_context_comparison_pending]
- Forgejo `7730a8061955bec36221f38d1630d929f248b2c5`: fix: filter issues by enabled repo units when populating dashboard lists (#14252) [worlds_project_enabled_features_comparison_pending]
- Pixelfed `7dbfc3acad3d5841c14c9e8c658b638c4d13c251`: Retry NewStatusPipeline on transient infrastructure failures [infrastructure_retry_classification_comparison_pending]
- Discourse `293417c4942bc3810471608a497fe2bbf3060962`: FIX: Allow custom flags to be edited and deleted (#44064) [declared_moderation_editability_emoji_sequences_comparison_pending]
- Discourse `875b2a384d17fb3d09f5ffc4cdd22c49a7b6607d`: DEV: Preserve nested model defaults in service contracts [nested_partial_update_value_semantics_comparison_pending]
- Hollo `64f6d37c711b9e60e05800fc0e4e22ecaefd1ec9`: Upgrade SimpleWebAuthn to v14 [passkey_attestation_dependency_bundle_comparison_pending]
- Pixelfed `75a8d1562447c3974a38c373174dfef291c04ceb`: Add BlockSyncTest sender tests [block_sync_disclosure_native_authority_comparison_pending]
- Pixelfed `91f54c0d0ff0c3e0538f88c33e770e12eb5e113e`: Fix Direct Message shims. Fixes #7441 [direct_message_id_context_visibility_comparison_pending]
- Mastodon `7ad82554f85618959918293b66935a36ac714eb3`: Refactor FASP capabilities into own db model (#40763) [versioned_capability_operator_state_comparison_pending]
- NeoDB `ab72b6521070f9c73c92f2002ddf3996937f217e`: fix: clean remote and scraped JSON, limit API text lengths [native_decoded_nesting_and_preview_storage_qualified_catalogue_budget_assessment_open]
- Fedify `66e8f1f5bbbc2eaa321c8cd3bdd784429bd416ef`: Implement atomic Redis KV swaps [atomic_ha_raw_state_authority_comparison_pending]
- Fedify `b789935e327d269ffef9dbaa12455d19535809fb`: Merge pull request #1061 from dahlia/bugfix/koa-express-fastify-request-bodies [lazy_request_body_native_route_ownership_comparison_pending]
- Discourse `b81bee142d364526b432788251986871952b5ddb`: FEATURE: Add workflow action for changing site settings (#43516) [maintenance_settings_native_privilege_comparison_pending]
- Discourse `b3b4111b252c898ab64b017db3cfdcb8f48169c0`: FIX: Resolve embedded comments through URL aliases (#44046) [verified_url_alias_native_lifecycle_comparison_pending]
- Discourse `811c607d3e405356d71a6233f3349316dfdaa935`: UX: Confirm languages before translating theme text (#44070) [background_manual_edit_native_lock_comparison_pending]
- Pixelfed `79b51d011af7305390a0eae9d5b2475b71706e0e`: Finish BlockSyncService methods [block_reconciliation_complete_authority_comparison_pending]
- Forgejo `d4b985b66cceec6e837b18db25359239715049c1`: feat: team membership provenance tracking (#14117) [membership_origin_native_authorization_comparison_pending]
- WordPress ActivityPub `859fad77ce0684d0d94346b03771a2efffbf81ea`: Read outbox rows as they are stored (#3810) [native_immutable_outbox_payload_owner_comparison_open]
- Discourse `4e01a6f3631c49a7cebcad52fd96b2ad7ae3a5ec`: FEATURE: Expose topic status changes as workflow building blocks [native_committed_status_transition_owner_comparison_open]
- Discourse `f84081dc583013b58429002ea0792a8a89847f1c`: FEATURE: React to user lifecycle and moderation changes [native_moderation_expiry_identity_owner_comparison_open]
- Fedify `159ea47161e400f818718ce7566960277e5379b6`: Merge pull request #1117 from dahlia/feat/obj-dispatchers-tombstone [native_tombstone_privacy_implemented_portable_dispatch_assessment_open]
- Fedify `db2b8571b5bf16d558665a935ab653b8aadebd55`: Merge pull request #1164 from dahlia/fep-ef61/stop-refetching-portable-actors-after-gateway-key-verification [native_http_identity_fixture_adopted_portable_transport_proof_comparison_pending]
- Bonfire `ded88a543ce220f236e4f87e0280676a94a496dd`: https://github.com/bonfire-networks/bonfire-app/issues/2314 [native_larger_bundle_patch_review_open]
- NeoDB `a1335c2ed0d65e2c46963eefd262fbae1f3031da`: feat(takahe): resolve an alias actor URI to the actual identity [authored_alias_contract_reviewed_native_identity_comparison_open]
- PieFed `65a6a79acdfff638f2cd1fa1bb528ae1e380fe6a`: ignore reposters [native_larger_bundle_patch_review_open]
- Discourse `a27a41cf6d6c1a596361e4d1601f88f81fad58bd`: FEATURE: Add group read tools to the MCP server (#44136) [native_larger_bundle_patch_review_open]
- WordPress ActivityPub `4f8babf2bf29799d86c4304aab3a125c9e518331`: Add Federated Quote block (FEP-044f) (#3803) [native_larger_bundle_patch_review_open]
- WordPress ActivityPub `f526c581ee3bbc312dd2188f23cfe43eebcf564c`: one rate limit for every endpoint that has one (#3830) [native_endpoint_rate_limit_contract_comparison_open]
- Fedify `02e1dadd967cc8a0d479c90cbbbe67a2b1351fc9`: Honor suppressError for embedded parse failures [native_larger_bundle_patch_review_open]
- Fedify `5bff017bef40c71c22ba01c208720e13027a1ff9`: Merge tag '2.0.29' into 2.1-maintenance [native_larger_bundle_patch_review_open]
- Pixelfed `a4b4fb3a583c4de5f603fa03092d580336d208c3`: Merge pull request #7451 from pixelfed/staging [native_larger_bundle_patch_review_open]
- snac2 `f12039c6817ce297bd3380ffa9116a1d5587a850`: Defer requests of posts with mismatching keys. [native_resolved_signer_trust_boundary_assessment_pending]
- Discourse `299097c5b3f49b08c83b89df76f30a60a6e37316`: DEV: Trigger an event when a Pitchfork worker times out (#44110) [worker_timeout_health_signal_contract_stage4_open]
- Pixelfed `1c9cae3989654c41c9ea005039521ec7f659eff9`: Update filesystems.php [private_media_group_and_replication_permission_stage4_open]
- Pixelfed `961ef37fe9b7b28fa992030a031789a848e81a91`: Modify MEDIA_TYPES and add MODERN_MEDIA_TYPES [modern_media_decoder_browser_capability_stage4_open]
- PieFed `4eea6189080caae82a4f5296cd490edbab8c823f`: jpegxl [jpegxl_decoding_proxy_and_browser_contract_stage4_open]
- NeoDB `431106f301752d9f9d83e4535fc0767738111048`: perf(journal): batch item lookups when syncing remote list members [native_catalogue_page_chain_visibility_implemented_wire_assessment_open]
- NeoDB `f3aa15b0b4dc7217a6229abb703e3c8f0c0272a3`: fix(catalog): fix legacy metadata [native_catalogue_legacy_readtime_recovery_qualified_retention_assessment_open]
- Misskey `9129a3eb980407770e32e31789e57991b6d0f078`: Update CHANGELOG.md [ci skip] [security_release_note_trace_pending]
- Fedify `3bd7c39bf473bfcfd8f99c86ab6da531f087f27a`: Avoid a self-comparison in a portable request test [portable_identity_freshness_fixture_comparison_pending]
- Fedify `5022f86a02f06789d3a6e0b750384e1389fbf23a`: Stabilize portable media timeout test [portable_media_timeout_fixture_comparison_pending]
- Fedify `8882d398a86044a12de2c901fc5d4ea01ae5ecc9`: Mention compatible IDs in the proof key rule [portable_proof_cardinality_comparison_pending]
- Hollo `ebd1ddff7946d97ddff8674da6cefdcc9eea1a61`: Enable ALLOW_PRIVATE_ADDRESS in test environment [test_ssrf_scope_and_mock_hosts_comparison_pending]
- WriteFreely `4dc99d9fb5e6970ed4381a4ecb0c25614be59a63`: Merge commit from fork [login_redirect_local_paths_comparison_pending]
- Forgejo `e0d8002951ba808b2076bc4cb7fa06bf3ea8a97b`: chore: fix intermittent test failure in `TestAPIAuthWithAuthorizedIntegration` (#14562) [oauth_fixture_cache_namespace_comparison_pending]
- Fedify `5ac6f4acd510553095541ff944ff9fab7e61db8e`: Document the embedded-key exception in changelog [portable_actor_embedded_key_binding_comparison_pending]
- Fedify `f5a908b7293675ccad1a91b655bf41375b2832ee`: Reject lossy compatible ID bases [portable_relative_base_identity_comparison_pending]
- Fedify `6289fa2bf53a874cd71c64ca4ed57015ed0acc5e`: Avoid acct:null subjects for portable actors [portable_webfinger_null_subject_comparison_pending]
- Fedify `cad9312a5143cf417fa7fec5c6f8559fb91a7663`: Keep portable followers pages on the same filter [portable_collection_filter_identity_comparison_pending]
- Fedify `84a84179565f814d304cd5c93459c022825af6a9`: Unify FEP-ef61 gateway URI checks [portable_gateway_origin_predicate_comparison_pending]
- Discourse `7796f96049848d6ebc3c35d16c1df0780356af5a`: SECURITY: Require topic-edit authorization to change topic category via posts update (#43401) [topic_move_root_and_destination_authorization_comparison_pending]
- Fedify `883a1634d84850068a665dbe2b130c71f71db33c`: Fold every entry of a portable inbox into one [portable_inbox_all_aliases_comparison_pending]
- Discourse `ce1ea382ebb35e4f13dea653aa5a99f7c2fa9027`: FIX: Prompt anonymous users to log in before MCP authorization (#43975) [oauth_anonymous_login_resume_comparison_pending]
- WriteFreely `5d1bc057e86aafb6888bf301376b46ea5e0620e7`: Merge commit from fork [dial_time_ssrf_ipv6_transition_comparison_pending]
- Fedify `b8d3edffc8f209bf4a4a060e4b02990f8a0b97af`: Serve empty portable collections with totalItems [portable_empty_collection_comparison_pending]
- Fedify `49f3e602bd60fbb0b05a7d61e46cc9d50c32043b`: Stop refusing collections over free text [portable_identity_structural_expansion_comparison_pending]
- Pixelfed `e7c244684ef261b05c230e11dc8619770d86343a`: Normalize origin host from validated hop for header forwarding [redirect_authentication_origin_comparison_pending]
- Pixelfed `dba24e9caf1e2456a521725533b5e5d1b2053097`: Invalidate FollowerService cache when removing followers on go-private [follow_revocation_cache_commit_comparison_pending]
- Hollo `356874d7b856d30c359fef95cae827d4c4c8cca7`: Upgrade Fedify to 2.1.24 [federation_security_advisory_triplet_comparison_pending]
- Fedify `8f1ed3b45312fd4facab3d9b9f15d353087f776d`: Read RFC 9421 request bodies once [rfc9421_multi_label_digest_comparison_pending]
- Hollo `42f5f53a6f450b9f4e2a9be8ac94691c68c49b13`: Merge tag '0.9.19' [security_release_dependency_reconciliation_comparison_pending]
- Discourse `211a65e4faba95a18fb1dd217cd94b5cb3e70cdd`: FIX: Support MCP OAuth when login is required (#44096) [machine_oauth_private_instance_policy_comparison_pending]
- Fedify `c29a03d485cd82678a3cae123e5df5b3f5868c7b`: Merge pull request #1102 from dahlia/fep-ef61/compound-proof-checks-ld-sig [compound_proof_signature_input_boundaries_comparison_pending]
- WordPress ActivityPub `1f5ebab6c230ae239078dafc57b26dec2a781eee`: Require the read scope on every path to owner data (#3814) [oauth_read_scope_transport_cache_parity_comparison_pending]
- Fedify `24fc6f367c5bd258aa500526f499be24bf85b780`: Make portable inbox forwarding limits configurable [portable_forwarding_budget_comparison_pending]
- Fedify `e442bb31efe84b09891134e1a8c73bd933575ccd`: Reject lossy portable ID paths [portable_lossy_id_comparison_pending]
- Fedify `e5d2d9ce6423849b0f3d16172bd32ede8cc4e17a`: Allow explicit gateways in object lookups [portable_gateway_lookup_comparison_pending]
- Fedify `21742762f59df885c7ed5ca4f03f7278dff8273a`: Exempt keys at ap: URIs embedded in portable actors [portable_embedded_key_trust_comparison_pending]
- Fedify `9fc00b3b86b288777ec76cca2b31fd8fe44c43b5`: Forward hashlink media requests in Next.js [hashlink_media_route_comparison_pending]
- Fedify `53db5573bf8e31098bc8d33bb14aede193f580bc`: Compare portable activities with actors by DID [portable_authentication_origin_comparison_pending]
- Fedify `141f0b07f8fbba0f65bfb3354c24656db7787ee7`: Serve portable tombstones through gateways [portable_tombstone_authority_comparison_pending]
- Fedify `d46a94e3f2580b4fe4e0e91970fc160e1d29b5a6`: Validate the gateways of portable actors [portable_gateway_shape_comparison_pending]
- WordPress ActivityPub `9b7d30880b2a7e68aa5b9565b58bb93d55e71155`: Fix the dates and hidden recipients on outbox and inbox reads (#3320) [queued_activity_time_and_blind_audience_comparison_pending]
- Fedify `647882f56cf5684903fd2c8c98d36b7dc00275c9`: Support WebFinger for portable actors [portable_webfinger_identity_comparison_pending]
- Fedify `2c9bf57552a8bda4517aeb77db1142103217647c`: Serve portable collections through gateways [portable_collection_authorization_and_provenance_comparison_pending]
- Mobilizon `121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a`: update dependancies [dependency_security_qualification_open]
- Gancio `28181f0c8198848262158e405a87d9ff37de2fa7`: verify inbound Object Integrity Proof [local_integrity_proof_transport_assessment_open]
- Gancio `311f583d87bb639c5386712bd5c52d03e1cad5b8`: minor on actor key retrieval [local_key_url_boundary_qualified_exact_key_binding_assessment_open]
- Gancio `6a24f8e139e5d8ee540fbba6810cd4a1e55696d6`: cleaning and understanding AP implementation [local_activity_authorization_assessment_open]
- Fedify `775bbc35035722d1233552f716584087901641fc`: Refuse rebuilt signed children in portable sends [patch_reviewed_portable_transport_gap_open]
- Fedify `87ce346545628c22b235781a4774f7a03e784377`: Detach LDS before checking compound proofs [local_boundary_qualified_portable_transport_gap_open]
- Gancio `900b727bbb04761a9bec8895173b8679dc982d2a`: cleaning keys management [local_exact_key_and_proof_assessment_open]
- WriteFreely `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89`: Prevent IPv6 transition-address bypass in federation guards [patch_reviewed_transport_security_assessment_pending]

## Pass 5: Already staged changes awaiting consolidated qualification

180 rows; 153 original targets; 139 scheduling groups.

- Official Nostr NIPs `b82211e96c6dad616ed2ea43034c1c621256b745`: Add kinds 10040, 21059, 33534 and 38000 to the Event Kinds table (#2483) [native_event_registry_compared_private_workflow_implemented_qualification_pending]
- Gancio `960a571c1ad7ab4e7e6562029169225b2d329f1c`: update deps [shared_dependency_refresh_qualification_pending]
- Mastodon `fcddb6b9a22115582239bdd3a56cbcbfb2cb019d`: Redesign: Fix "View more" button shown in thread view (#40773) [implemented_status_content_lifecycle_qualification_pending]
- Pixelfed `ffcb8a3be5674d6f230ecef97fe50819c4af49f3`: fix delete location [implemented_event_location_presence_qualification_pending]
- Pixelfed `eb2ad3330db71d6728009241120d8dffc137de2b`: Merge pull request #7560 from pixelfed/staging [implemented_bookmark_current_visibility_qualification_pending]
- Mastodon `07144eda6524341446784b1727ca64af3d23ec05`: Resolve react hooks `exhaustive-deps` JS lint warnings (#40686) [native_autosuggest_dom_listener_lifecycle_qualification_open]
- Pixelfed `b0027a5dfc60530fba5d22541103098bd391708f`: Correctly handle visiting the website with a fully qualified username [implemented_native_literal_handle_host_matching_qualification_pending]
- Discourse `e656c0306a536cc30fa7ae002cee381dba1aa348`: FIX: Wrap long event descriptions on narrow screens (#44154) [native_event_details_layout_qualification_pending]
- Bonfire `1391e493268f9cc09395fed28bb0eb13089ccaf3`: tests [native_exact_byte_digest_parser_qualification_pending]
- Fedify `1f9bc07aea1c557ff4dd685b404e3088a0bd1646`: Lower suppressed vocabulary log level [native_remote_fetch_callback_failure_preservation_qualification_pending]
- Pixelfed `2378df05455ef790b971137cc6fdd2f2d3626465`: Fix DirectMessageController composeMutuals pagination [native_account_search_pagination_qualification_pending]
- Forgejo `6ca49621f4600c370b79ba273ec59fc4fca2b4db`: fix: avoid unconditional UPDATE query in diff view style preference (#14604) [native_settings_coherence_noop_qualification_pending]
- Discourse `0d59d37189913b2d7b742dbe3b7360119ec2cffd`: SECURITY: Limit generic topic timer endpoint to externally settable public types (#43992) [native_scheduled_public_operation_boundary_qualification_pending]
- Discourse `c02ca7b231a478cecaa514cca7913fbb90a7b0ae`: FIX: Unpublish a topic's published page when converting it to a private message (#44069) [native_public_audience_artifact_revocation_qualification_pending]
- Forgejo `8d4835bb8f54f837e9879fb270bc32e82cc3825c`: fix: icons in milestone and project metadata not being consistent with how icons are used elsewhere on Forgejo (#14435) [native_issue_lifecycle_presentation_qualification_stage5_open]
- Pixelfed `d2435551fd62b1139facdd79dc590f18f862ad1c`: Update StatusHashtagService, fix array offset error [native_partial_status_hydration_implemented_qualification_open]
- Mastodon `3640cbe10c3de6f0e8313280bfc62b50f6b3cdba`: Fix overflowing modals not being scrollable on iOS (#40725) [native_ios_modal_hit_testing_implemented_qualification_open]
- Fedify `2518e3bb163832f8150c2f186e3d59d99622ceac`: Keep personal inbox messages off the shared key [native_personal_inbox_identity_release_qualification_pending]
- Mastodon `0d413257191e343a313c5e74c203bd9a87a1bf2d`: Fix rate limits not normalizing submitted e-mail addresses (#40658) [native_parameter_identity_counter_qualification_pending]
- Discourse `830dd55edd7ec8c90343f38df9914c72dbb0ca4b`: SECURITY: Require whisper authorization when changing a post's type to whisper (#43940) [native_local_update_owner_destination_shape_qualification_pending]
- NeoDB `1ef3b31c111265d0f85f028e398acee539f17d2c`: fix(catalog): save podcast episode duration from RSS feeds [native_podcast_materialization_implemented_qualification_open]
- Fedify `e3c5ef8e373fa6f7edbb3de13b8158ba906a89f2`: Accept publicKey references to assertionMethod keys [native_https_assertion_reference_portable_trust_comparison_open]
- Discourse `a18e8ffbe6d577fdae6a054256dac71462186a47`: FIX: Prevent duplicate chat sends during message preparation (#43973) [native_chat_submission_and_cache_qualification_stage5_open]
- Discourse `49ef283b6d0ffb1c65dabcf70481b65d05b74e5d`: SECURITY: Prevent queued replies from adopting client-supplied category as review scope (#43978) [native_persisted_reply_parent_context_implemented_qualification_open]
- Pixelfed `6fb64968fb6eb25df3e5759e0159fb5f5acf56fb`: Preserve emoji media on failed reimport and bind collision key to fetched host [native_emoji_refresh_ownership_storage_qualification_pending]
- Pixelfed `398a3dd3ba9008326d64256fad2d33dd66c80786`: Merge pull request #7550 from pixelfed/remove-pf-local-avatar-to-cloud [native_ha_avatar_storage_policy_qualification_pending]
- Bonfire `65cb2654ab8c28ff079262e4796a546508cf318a`: up [native_group_join_request_lifecycle_qualification_pending]
- Mastodon `57d8980d716f17369c5215eee272ac0418f8dc6a`: Redesign: Always show footer links on the about page (#40697) [native_about_locale_workflow_qualification_pending]
- Misskey `ba7f23ab03bd4220f96ec5443c8e13ca7ff8a68f`: Merge commit from fork [native_stream_subscription_lifetime_qualification_pending]
- Misskey `4ef6cbe2af74d3849c6a4e36d913a740596e4855`: Merge commit from fork [native_push_delivery_retry_policy_qualification_pending]
- Fedify `131975880a3ee1efbe389642694c0f54590b94c0`: Flatten the landing page buttons [native_configured_theme_button_contrast_qualification_pending]
- Mastodon `f0c4e511da63989fa4c4209885b03f2d2a4f61d3`: Status redesign: Don't show "to You" when you are the author of a message (#40657) [native_direct_conversation_workflow_qualification_stage5_open]
- Misskey `11692e5ebf44fafb58130a982049b4ea1ee53f0d`: fix(frontend): Ã£Æ’Â¦Ã£Æ’Â¼Ã£â€šÂ¶Ã£Æ’Â¼Ã£ÂÂ®Ã£â‚¬Å’Ã¦Â¦â€šÃ¨Â¦ÂÃ£â‚¬ÂÃ£Æ’Å¡Ã£Æ’Â¼Ã£â€šÂ¸Ã£ÂÂ§Ã¥Â¼â€¢Ã£ÂÂ£Ã¥Â¼ÂµÃ£ÂÂ£Ã£ÂÂ¦Ã¦â€ºÂ´Ã¦â€“Â°Ã£Ââ€”Ã£ÂÂ¦Ã£â€šâ€šÃ¤Â½â€¢Ã£â€šâ€šÃ¦â€ºÂ´Ã¦â€“Â°Ã£Ââ€¢Ã£â€šÅ’Ã£ÂÂªÃ£Ââ€žÃ¥â€¢ÂÃ©Â¡Å’Ã£â€šâ€™Ã¤Â¿Â®Ã¦Â­Â£ (#17965) [profile_refresh_dirty_notes_qualification_pending]
- Misskey `a10fdf706c5898af8b596250d2a17ce15d7212c9`: Merge commit from fork [native_private_relation_collection_owner_qualification_pending]
- Discourse `028d988548c467305acd5d397f5012a799cc6a22`: FIX: Show account confirmation for inactive signups (#44197) [inactive_signup_native_qualification_pending]
- Pixelfed `e99893890b9f47dd69a9dd4948dbd03db389ad38`: Add AppService, an optimized config reference that does not have its own cache level so admins can easily make changes that get reflected instantly. [native_runtime_capability_freshness_qualification_pending]
- Forgejo `43d185d07796d50127e49be6586a6e40ea176ac1`: feat: start oauth2 process immediately if its the only available login source (#13517) [single_provider_login_native_qualification_pending]
- Mastodon `07e58b141049f5d5e58de1f16e1ab3419c21311a`: Redesign: Allow clicking anywhere in column header to scroll up (#40727) [native_column_header_scroll_qualification_pending]
- Mastodon `a32a3973dbb5bc243aadd7f04522e3b8a48edeed`: Redesign: Use new design for "Copy profile link" button (#40649) [native_clipboard_delivery_qualification_pending]
- NeoDB `0f2b4dc9a1b45f46f641afe8374a98f9254b2450`: perf(takahe): batch hashtag upserts when a post is created or edited [native_hashtag_batch_normalization_qualification_pending]
- Fedify `e8ede09918acadeb6303a13d01f3d20c68ea7bef`: Cover dispatch context failures in inbox reports [native_relayed_create_fetch_acknowledgement_qualification_pending]
- Mastodon `fe2ea1342c0cfa6542985944fa868da506aa48dc`: Redesign: Fix column headers on profile subpages (#40704) [native_profile_subpage_identity_qualification_pending]
- NeoDB `3a3a07c5c918d4ba0cb64d2ced935e09e0b88235`: feat(social): show the author handle in timeline and notifications [native_actor_identity_repairs_implemented_qualification_open]
- Forgejo `8921358345d7ee42daf4fb478adfd4c782402a6f`: feat: tighten JWK parsing and encoding for ECDSA curves (#14445) [native_public_jwk_and_dpop_key_shape_qualification_pending]
- Discourse `ba74bb404ab4439f5b1f0204e848d62099db8ae1`: SECURITY: Restrict category chat MessageBus events to eligible users [native_stream_render_audience_enforcement_qualification_pending]
- Pixelfed `38bc6dde199caded7ab42cebe429c8b4b0acff85`: Route privacy modal through password confirmation on 423 [sensitive_action_native_qualification_pending]
- Misskey `1967f80d24696b060a3a5c27ef7aad00b6d5568a`: Merge commit from fork [native_invite_transaction_current_claim_qualification_pending]
- Mastodon `63574bd275edfb7b6e277abef2df8223550f271d`: Composer redesign: Sensitive field prevent from submitting and change label (#40749) [content_warning_keyboard_implemented_qualification_pending]
- Mastodon `6511e595ecf36205a1745965de4563aaea67f9b6`: Redesign: Add follow requests indicator to notifications page (#40683) [follow_request_native101_navigation_implemented_qualification_open]
- Pixelfed `0be36f758f5df7662c586783af39801e9a65fa0e`: Apply viewer visibility filter to pinned statuses [native_authenticated_pin_audience_qualification_pending]
- Pixelfed `626db158a4304b91482cd51d5f1078f53bc3061a`: Enforce hashtag follow cap on the web subscribe endpoint [native_hashtag_atomic_quota_and_api_response_qualification_pending]
- Bonfire `8b45f8fc735ae1dc6dcefaca6d5623022a4cdd79`: https://github.com/bonfire-networks/bonfire-app/issues/2325 [typed_worlds_feed_filter_qualification_pending]
- Pixelfed `70e62dc644370a57a410b868595406a4abc0dc1d`: Encrypt protected config_cache secrets in cache, not just DB [native_configdb_authenticated_storage_and_ha_key_bootstrap_qualification_pending]
- Discourse `93a0f72f4b45566ac724f986811e64937686d9a0`: A11Y: improve focus when navigating to a specific post (#44200) [rendered_post_navigation_focus_qualification_pending]
- Mastodon `87de690f9b250a40f66930cbe4e295b02b530a01`: Redesign: Hide mobile compose button on pages that aren't primarily post feeds (#40698) [mobile_contextual_composer_qualification_open]
- Fedify `8ddde7bd6f7b7e98043618c597c9f344faaf936b`: Document the delivery-not-awaited rule [native_durable_inbox_handoff_qualification_pending]
- Pixelfed `ec7a7d043db3f8084c2248a77677cda9736d2fc0`: Block suspended profiles from story viewing endpoints [native_inactive_publication_authors_qualification_pending]
- Forgejo `38a11b41f6dafca5dce8935f463d5c9189e544b3`: feat(cmd): allow password to be read from stdin (#14164) [native_cli_secret_transport_redaction_qualification_pending]
- Discourse `ce771c0e6829a0586395317289c5c48ff5ed2d9c`: SECURITY: Enforce single validated locale for image caption authorization and lookup (#43934) [native_translation_scalar_cache_contract_qualification_pending]
- Pixelfed `785630f60d6f043e719e5f14672d08ae38fae9ee`: Match admin NSFW lock across both moderation modlog shapes [native_local_sensitive_overlay_implemented_qualification_open]
- Forgejo `6da0518d095d2f75cbada58bca11ac8d88a0a1d1`: chore: setting/security better testing, refactoring, add onlySymmetric() and onlyHS256() key config constraints (#14406) [native_jwt_key_family_qualification_pending]
- Pixelfed `ed699ff35974e1619f0479a76ea6d53dfd38638e`: Lift sensitive and spoiler_text for _pe reblog rendering [native_boost_content_warning_policy_implemented_qualification_open]
- Discourse `06674ff3ce16450c66793813c7863d2b29c05a9f`: FIX: Keep the category save button busy while redirecting to the new category (#43955) [native_group_worlds_submission_lifecycle_qualification_pending]
- Mastodon `0f5aa7194f2d533e64c025ee95c7d9860e524eb4`: Redesign: Re-add "mark all as read" button to notifications page (#40667) [notification_controls_native101_announcements_implemented_qualification_open]
- Fedify `bb645217090301e4fbb8e9d51da9280e47222fac`: Merge pull request #1043 from Palcimer/issue-1015-IRI-valued-quote-URL [native_atproto_optional_quote_iri_qualification_pending]
- Discourse `62b892f6c32e12e926ce4869f04dbd9cef7674ce`: DEV: Cleanup MCP server activity page (#44043) [native_admin_log_date_scope_and_stable_pagination_qualification_pending]
- Mastodon `0a8f15aa141b15bc4bc129785b4ee7d480515c13`: Redesign: Add tooltips to icon buttons (#40737) [accessible_tooltip_native_repair_qualification_pending]
- Discourse `cd771af1ea1d192a204946a4d634006ef216dcad`: FEATURE: React to publication schedules without polling [native_atomic_scheduled_publication_lifecycle_qualification_pending]
- Fedify `2659f5ae566621106b7f3a450f99197a236b63a1`: Bound alternate document resolution [native_document_key_context_portable_owner_comparison_open]
- BookWyrm `2e3c0c96cb73915f69b851f078500c44bb4832df`: Splits out and adds more tests [native_read_only_library_quality_implemented_release_qualification_pending]
- Sharkey `2f1b726a80e0db8b5aa6273afb69c578882c1481`: merge: frontend performance improvents, fix #1332 #1333 (!1319) [native_clock_input_select_geometry_qualification_open]
- Gancio `32adff460119950f55aff3f1de7e69215235e7a3`: getFetchError frontend util [native_api_error_feedback_implemented_pending_release_qualification]
- BookWyrm `3c92253d7fba4537f56529171d1f980594de0eac`: Merge pull request #4194 from bookwyrm-social/data-quality [native_book_quality_workflow_implemented_qualification_open]
- Funkwhale `3d2c8aa895b001f57baabf20d59c37b4cb153c35`: fix(front): put instance settings out of modal in about page and fix some visual inconsistencies [native_public_server_facts_workflow_qualification_open]
- BookWyrm `4a8c3ac602e2fc7d0c3889343d3c7b9ca40fe886`: Merge pull request #4178 from qbi/qbi-federated-users [native_staff_filter_context_qualification_pending]
- BookWyrm `56950560c9942efc139879fa90a32c82de809353`: Merge pull request #4169 from bookwyrm-social/work-view [work_edition_editor_adaptation_implemented_qualification_pending]
- Funkwhale `64dde65ad75603c16e7712b23c0906fe78c5864b`: fix(ui): In mixed groups of buttons, make all radii conform to largest button [native_compound_control_geometry_qualification_open]
- Funkwhale `6a7835ff6b848d99fb69f0cdb7e99d2a89029bff`: fix: fade inline end of inputs, not start [native_input_affix_geometry_qualification_open]
- Gancio `780639a0b171a04e8934e9ac4a27cf8a997e7e65`: fix: always check for user is_active each session [native_authentication_authority_implemented_pending_release_qualification]
- Lemmy `87233c6fc5b58ca41453b9e4b1fee69f865c1a3f`: Improve error message for OauthLoginFailed (ref #6609) (#6675) [native_oauth_response_diagnostics_implemented_qualification_open]
- snac2 `8f6b982d58266bcff1bf767a56f19c356576d9e9`: Log when a quoted post is requested. [native_quote_queue_diagnostics_implemented_release_qualification_pending]
- Gancio `97060e7ab14e8decca6bb9be06c965a797bbac3e`: fix: redirect to html event when coming from federation [native_event_html_route_implemented_pending_release_qualification]
- NodeBB `97de7b82293b2ee0efbeed85a125aeede7b6ee53`: fix: chat message flag notifications went to global moderators (#14888) [native_report_audience_consumer_qualification_pending]
- BookWyrm `ad10fa48eb863ad6ab5c36285be8c69436ccf927`: Normalizes file structure around data quality/duplication [native_operator_quality_workflow_separation_implemented_release_qualification_pending]
- NodeBB `b9121aab96dfd7ddb8372c8961e85a574130467a`: fix: only administrators and admin:users holders handle user flags (#14890) [native_report_permission_consumer_qualification_pending]
- Mastodon `cc10de7b97ba491f5633307d3dc417c786877a07`: Change account self-delete confirmation to be more lenient and recall current account (#40733) [native_self_delete_identity_session_qualification_pending]
- Gancio `d201a05368fd48fd2672edf4f331cf68073315f9`: test: mock ofetch in geocode test so the CI does not call nominatim [native_geospatial_wire_boundaries_implemented_pending_release_qualification]
- snac2 `de7ca50ba5dc33b1c6d4328d44e59a2eb13adc65`: New configuration directive 'force_ipv6_requests'. [native_transport_controls_implemented_qualification_open]
- snac2 `e5a0a585d2850e4d8724ec26e76a53907fcd2a0d`: In html_entry(), get children from the object storage instead of the timeline. [native_stored_thread_visibility_controls_scoped_qualified_release_pending]
- Gancio `e91646cea00c3a2e8a6b08b39973eb69bb5ddff8`: fixing unit tests [native_gancio_action_contracts_qualification_open]
- snac2 `ff95618e05360d9b85998ac5d7dcf83750e6c578`: New knobs xs_curl_force_http1 and xs_curl_force_ipv6. [native_transport_controls_implemented_qualification_open]
- Pixelfed `f617744851ff98899025117a97fb0f8ea712703c`: Fix collection item reorder shuffling on PostgreSQL [native_curated_collection_order_qualification_stage5_open]
- WriteFreely `500a04e1100c3bd456f6f3b12cc90cca36436c76`: Merge commit from fork [native_local_group_atomic_admission_and_setup_qualification_pending]
- PieFed `a1b0061f1493b6ee5b0489037c328b7eea93cbbf`: private community tweak [private_group_collection_visibility_native_qualification_pending]
- Discourse `14a1a2097b1d9f03b0a7e59e33ff35a5c7026eb9`: FIX: Preserve external upload store checks (#43505) [native_upload_admission_and_io_qualification_pending]
- Discourse `e04b7446e211d601a96ced68b944abe7dd3b9439`: FIX: Encode Unicode avatar URLs in Markdown endpoints (#44106) [native_media_url_serialization_qualification_pending]
- Pixelfed `94b2b6fd714c7ad427e88d56a358c9d2f220c82d`: Verify against source on the adopt-existing-destination path [native_verified_media_reuse_implemented_qualification_open]
- Misskey `b92a94eb9341f44ad68f5d2c73a489a322875319`: fix(backend): harden db operations (#17963) [dynamic_sql_bound_mutation_native_qualification_pending]
- Pixelfed `52762e6bdc636866d3d32a428c7f6a6cceeb3bf8`: Invalidate follower following-count cache on follow-request accept [accepted_follow_authoritative_row_cache_qualification_pending]
- Pixelfed `c18a76f4dab169307ee0720829fdb1eb784fac38`: Update FollowerService, change mutuals algorithm [native_contact_order_and_filter_qualification_pending]
- Pixelfed `5edafeaac695c363a45e6e0ad651cde1a9497241`: Classify mixed photo and video imports correctly [native_mixed_media_preview_qualification_pending]
- Pixelfed `7a602928496853881a316ea0c0123acc83ddf98d`: Purge status_edits on remote status and profile deletion [remote_delete_edit_history_writer_and_media_cleanup_qualification_pending]
- Pixelfed `1975cba5fc3477918e196bea2acab0a937ec8a10`: Reset delivery failures on success even with a stale in-process memo [ha_delivery_state_serialization_qualification_open]
- Pixelfed `2185a8ed831a6e73284712306a3eca5e31914448`: Unify hashtag find-or-create across drivers with firstOrCreate [hashtag_identity_and_lock_order_native_qualification_pending]
- Pixelfed `3f3b9ff053f9ecefc61ad3eb003182447f07ac1d`: Invalidate custom emoji caches symmetrically on delete and toggle [emoji_individual_and_bulk_cache_qualification_pending]
- Pixelfed `3b758dfeacf3f1646fdcfae088462e5f2f828737`: Only evaluate top-level import dirs in clean-storage to avoid data loss [native_media_migration_lifecycle_implemented_qualification_open]
- Forgejo `de404702a4723eb193bb99c284043d426d40e24c`: fix: deleting a user w/ repo-specific access tokens or authorized integrations causes foreign-key violation (#14621) [account_deletion_auth_join_cleanup_native_qualification_pending]
- Pixelfed `6fe0e1c5707abd68998b8b08134c9f2d2752fcea`: Fire UserFilterObserver on remote profile delete to clear mute/block cache [actor_cleanup_physical_cache_invalidation_qualification_pending]
- Pixelfed `a311652f19fe6dde8ddc4f827b52474d774665aa`: Verify media migrations by size, not stale upload checksum [native_verified_media_reuse_implemented_qualification_open]
- Pixelfed `678e56a17950920fdf77df6e2c1608bb39c73d3f`: Copy import media before commit and delete source only on success [native_media_migration_lifecycle_implemented_qualification_open]
- Pixelfed `fbd5726d40a3ce3a906438b1b5de8b96162b8984`: Use keyset pagination when purging deleted account statuses [native_keyset_order_and_boundary_release_qualification_open]
- NeoDB `71321cc81b60af577007c378b148e9cd03744b3f`: fix(takahe): preview card strip invalid char [native_preview_persistence_implemented_qualification_open]
- NeoDB `9a442fe15cf158b55e56912a492be7e0d101ec50`: style(catalog): match the item card to the discover design [native_catalogue_presentation_qualification_pending]
- Discourse `d388a1cdda6ece0830137071e74437dead520f7d`: FIX: Stop successful uploads from reporting cancellation (#44153) [native_upload_lifecycle_repairs_implemented_qualification_open]
- Pixelfed `4ae051c43de5f1ccd91996f68176e322d9a415f3`: Merge pull request #7551 from pixelfed/staging [native_missing_status_author_admin_render_qualification_pending]
- NeoDB `0be801c7e7476aa4eb551bff8359bbfcc4de8688`: perf(api): serve item posts and the link timeline from the database instead of typesense [native_cultural_sql_visibility_and_dedup_implemented_qualification_pending]
- Hollo `52b4e6aa6c445355c76bdd9868a6eb634ee6e07a`: Index post foreign keys for cascading deletes [native_archive_approval_fk_index_release_qualification_open]
- Mitra `36617bff64cf1eda63a4e2fcc5d875e68e65eb8b`: Preserve groups containing posts during empty-profile cleanup (#261) [native_remote_actor_retention_implemented_qualification_open]
- BookWyrm `53f663aa036531d79a20e6cb547c4e5231453f4f`: Fixes create book flow [catalogue_creation_editor_adaptation_implemented_qualification_pending]
- Mitra `839afa8ae76a925a94f0feed206c48eeb50186b9`: Update find_empty_profiles test [native_remote_actor_retention_implemented_qualification_open]
- Sharkey `cfbac4c54f042120efe4568c691078fe768cb16f`: merge: copy renote-mute when migrating accounts - fix #1339 (!1329) [incoming_reblog_mute_migration_native_qualification_pending]
- Misskey `ef25ce0cd19b7b744087cac8e5821e0ad9ec897f`: Merge commit from fork [native_single_reader_parser_digest_qualification_pending]
- Mastodon `35c345010f65b74062bae1d16dcf16924ac6058d`: Update dependency doorkeeper to v5.9.9 (#40716) [native_oauth_grant_authority_qualification_pending]
- WriteFreely `5eb85c7430511423039fcca0e330d53e7ec72f95`: Merge commit from fork [native_collection_publication_owner_authority_qualification_pending]
- Discourse `da06ac82b6d2d2ab9449835c58cee532216e279b`: SECURITY: Resolve and authorize the topic's first post before setting last-checked attr... (#43996) [native_root_object_authorization_qualification_pending]
- Pixelfed `97776b9729a98099d5ebf2ecbdfa2336f9f63c52`: Merge pull request #7544 from pixelfed/fix/stateless-transformer-reblog-public-only [native_cached_boost_envelope_object_visibility_qualification_pending]
- Pixelfed `75a85ea47522b3279b84b868f7d00570ca96a4fc`: Require accepted follow before backfilling private posts in FeedFollowPipeline [native_accepted_private_follow_projection_qualification_pending]
- Pixelfed `464fbc8218276f38e561045d8c51287e9c78ecff`: Revoke OAuth tokens when temporarily disabling an account [native_cross_protocol_account_deactivation_qualification_pending]
- Pixelfed `29ec0e8739088a555fe080dc053d98a135aaa1bd`: Filter feed fanout by reblogged post original author, not just sharer [native_boost_original_author_sql_stream_parity_qualification_pending]
- Pixelfed `26cdd5ff6ee050d3bc1af69aa336d84d371c7761`: Merge pull request #7528 from pixelfed/fix/2fa-removal-requires-code [native_factor_removal_atomic_proof_qualification_pending]
- WordPress ActivityPub `d5c4a21982450e6c072dc454321128f72d1a442f`: Tighten the checks on the app consent screen (#3816) [native_oauth_consent_client_authority_qualification_pending]
- Pixelfed `97d212685a435562314fc50b4a9faec36026f307`: Harden FEP-044f quote consent handling [quote_revocation_bound_grant_qualification_pending]
- Discourse `87b72dd64418b06afa77730aa5ce608bff799950`: FIX: Allow blank OAuth2 secrets and redact debug credentials (#44049) [native_provider_callback_secret_boundary_qualification_pending]
- WordPress ActivityPub `24b06ea28bbee89a460b7d52664b381d718997ff`: Check the user's capabilities in the outbox write handlers (#3815) [native_c2s_object_collection_and_undo_authority_qualification_pending]
- Fedify `cf8ce465d845cb018d3e3b79a67730c40681aa0c`: Serve only public portable objects by default [native_cached_representation_access_default_qualification_pending]
- WordPress ActivityPub `9b0615f181046497885bc374e59d8f9e0eab600d`: Ask quoted authors for consent (FEP-044f handshake) (#3802) [quote_consent_durable_response_qualification_pending]
- Misskey `fb16c7f38574ebb9f94226cf800ac2078bf98426`: fix(frontend): MkModalÃ¥Ë†ÂÃ¦Å“Å¸Ã¥Å’â€“Ã¦â„¢â€šÃ£ÂÂ«Ã¨Â¦ÂÃ§Â´Â Ã£ÂÅ’Ã¥Â­ËœÃ¥Å“Â¨Ã£Ââ€”Ã£ÂÂªÃ£Ââ€žÃ¥Â Â´Ã¥ÂË†Ã£â€šÂ¨Ã£Æ’Â©Ã£Æ’Â¼Ã£ÂÅ’Ã§â„¢ÂºÃ§â€Å¸Ã£Ââ€”Ã£Ââ€ Ã£â€šâ€¹Ã¥â€¢ÂÃ©Â¡Å’Ã£â€šâ€™Ã¤Â¿Â®Ã¦Â­Â£ (#17968) [modal_absent_element_guard_implemented_qualification_pending]
- Mastodon `355bd3874713f401b9a5d992691f9b191f75c554`: Update Yarn to v4.18.1 (#40722) [dependency_upgrade_implemented_qualification_pending]
- Manyfold `05cc2f52cfed1383671f8bdaa4776b1b883622eb`: Bump electron-to-chromium from 1.5.433 to 1.5.439 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `0ff0f566a6dbaf8ebd9a2ec57b23f85be88e77f6`: Bump baseline-browser-mapping from 2.11.25 to 2.11.26 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `81085fac32948f727cb3efd429cea617c304b5f3`: Bump node-releases from 2.0.56 to 2.0.57 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `f50dbb78bf5dce797c98af4cb4c6ec1141cd9b56`: Bump @csstools/selector-resolve-nested from 4.0.1 to 4.0.2 [shared_dependency_upgrade_implemented_qualification_pending]
- Forgejo `8d85529a5ac427bf5701ab868146124b7da31dea`: fix: improve error message in case of token not found (#14540) [credential_redaction_implemented_qualification_pending]
- Ghost ActivityPub `f19861a4e58fd8630ab1be2f6433b160a47e213a`: Update dependency zod to v4.6.5 (#2193) [dependency_upgrade_implemented_qualification_pending]
- Manyfold `cdf16a9ddd3023dbeb3d35be2f294dc685706c7e`: Bump vite from 8.3.0 to 8.3.1 [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `6e47e18dfc29987a39e6ea4d7c179623d67e7238`: Update dependency @formatjs/intl-pluralrules to v6.3.15 (#40513) [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `2da3c74c405219023d55dc663068e7582ec77e10`: Bump @csstools/postcss-mixins from 1.0.0 to 1.0.1 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `43d94cf2562373537b94efaf50b79fc667e21cae`: Bump @csstools/postcss-image-function from 1.0.3 to 1.0.4 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `7a33ef84a0ebced4457481b5d52dcaf9b0dae082`: Bump @csstools/postcss-light-dark-function from 3.0.4 to 3.0.5 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `f075ef7a67df4ad9b68169f52322d9d565a32984`: Bump browserslist from 4.29.0 to 4.29.2 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `fc12025a19ca9fd857840dad4ef361b8b1223b29`: Bump @csstools/postcss-system-ui-font-family from 2.0.0 to 2.0.1 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `cfbc5d9727bd2c3e2a69a4128248b2d2b199c028`: Bump postcss-custom-media from 12.0.1 to 12.0.2 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `2864a2e7c55cf8513325d6edd973152a51d15892`: Bump @csstools/postcss-random-function from 4.0.2 to 4.0.3 [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `683db50b761c6cf8f458642bfb256ebe9c53626f`: Update dependency @unhead/react to v3.4.1 (#40579) [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `f47968cf3fb127a9b472127fec3b14f8d038d00d`: Bump @csstools/postcss-stepped-value-functions from 5.0.6 to 5.0.7 [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `533426839e34c83103fc2e6f373e1301edb36379`: Update dependency jsdom to v30.1.1 (#40696) [dependency_upgrade_implemented_qualification_pending]
- Mastodon `224cbcd869987295d6a4902419b900091f1a8865`: Update formatjs monorepo (#40176) [shared_dependency_upgrade_implemented_qualification_pending]
- Ghost ActivityPub `38a45617277e34db92c13ce7575c8cc6640602d8`: Update dependency @sentry/node to v10.75.3 (#2192) [dependency_upgrade_implemented_qualification_pending]
- Hollo `87c6ade09e309d2c9f4c3b0385f083144cd0d041`: Bump zod from 4.4.3 to 4.6.5 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `1482aed72ce5895784e838d28daf1abb7edf281c`: Bump postcss-lab-function from 8.0.12 to 8.0.13 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `76d799e9f7f941fdeb0775f788d83408a877c0f7`: Bump @csstools/postcss-contrast-color-function from 3.0.12 to 3.0.13 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `779fc1b6b6fd77e9474bacc061557a32c00335cc`: Bump @csstools/postcss-oklab-function from 5.0.12 to 5.0.13 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `97b0302beff11a8844d3f0865e1444cff5c4de7c`: Bump @csstools/postcss-color-function-display-p3-linear [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `cb5730e6e84a4fa3281efb60da3864127a93a3b6`: Bump @csstools/postcss-gradients-interpolation-method [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `f4c3c2f30fa4efccd9cb32c3aac031a0655a666b`: Bump @csstools/postcss-color-mix-function from 4.0.12 to 4.0.13 [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `301087af929f1470ac330a3b3f3e5072c54bb05d`: Update stylelint to version 17.15.0 (#40693) [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `d7bfa8613bb8ab846291a8f2576dc836e50d1bb7`: Update `eslint-plugin-formatjs` to version 8.0.5 (#40653) [formatjs_lint_upgrade_qualification_pending]
- Ghost ActivityPub `83f7b3715cf0ac80904b48599e8950d1404380b1`: Update vitest monorepo to v5.0.2 (#2207) [dependency_upgrade_implemented_qualification_pending]
- Manyfold `a45342db98e153fc4f090d1cbccb8ecf620ef58f`: Bump rolldown from 1.2.9 to 1.2.11 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `4aa9b94046ca06614582fdfbfbd2b46fda99d257`: Bump typescript-eslint from 8.70.0 to 8.70.1 [shared_dependency_upgrade_implemented_qualification_pending]
- Hollo `8a5c3b513cc0123f6783b0e55d395d59e9ebbc25`: Bump @astrojs/starlight from 0.42.0 to 0.42.4 [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `1c78491cb06760cecce3a1e57af65404e09775e0`: Merge branch 'manyfold3d:main' into fix-devcontainer [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `59af840e92b4ac33c476b60ecbb9a3a39b975d30`: Update dependency vite to v8.3.1 (#40719) [dependency_upgrade_implemented_qualification_pending]
- Mastodon `c63743b0c15a1e4349a940c842d756a8e0b3bfea`: Update `lint-staged` to version 17.5.1 (#40692) [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `1f1293f70382736e3deaeb4d600e1838eca231aa`: Bump sass-embedded from 1.104.1 to 1.105.0 [shared_dependency_upgrade_implemented_qualification_pending]
- Ghost ActivityPub `269beda00b23dbac7febcf58a11e35c55e381720`: Update dependency @types/node to v22.20.4 (#2191) [shared_dependency_upgrade_implemented_qualification_pending]
- Manyfold `55f424637806b1c4ea36ea977b0a06652476a0e5`: Bump rollup from 4.63.4 to 4.63.5 [shared_dependency_upgrade_implemented_qualification_pending]
- Mastodon `2d25dda4322c4139b9c779ee1846f9205f98a57f`: Update dependency dotenv to v18.0.4 (#40734) [native_html_owner_replaced_qualification_open]
- Ghost ActivityPub `277a8b279248b796dca890bad95bfb82f69373bd`: Update dependency node-html-parser to v9.0.4 (#2185) [native_html_owner_replaced_qualification_open]
- Manyfold `007102543e2a295d9fa4306ad3f5d5d1c5d714ad`: Bump three from 0.186.0 to 0.186.1 [shared_three_pair_updated_qualification_open]


### NeoDB 27ae9a27d63f50b44eb71ef38ebb93c426707d53 - trending statuses
- Implemented a bounded authenticated `/api/v1/trends/statuses` candidate in canonical BE, using only cached public Create activities and recent Like/Announce counts; anonymous responses remain empty. Added visibility, root-post, sensitivity, and discoverable-author filters, enabled the existing FE capability, added focused regression coverage, and updated BE CHANGELOG.
- Qualification is open. No test was run because the known Windows dependency build stops at `:captcha` before ExUnit; source review after the patch also identified a missing `Ecto.Query` import for `fragment`/`count`, so this candidate is not deployable until corrected and qualified. FE and production nodes were not changed.
- Correction to the NeoDB trending-status note: the earlier `Ecto.Query` import concern was overstated; existing project query code uses `fragment` within `from`/`where` macros with restricted imports. The actual Elixir syntax blocker was the C-style block comment in the newly added controller; it has been converted to valid Elixir comments. The focused test also no longer reads an auth user from the pre-request connection or attempts stranger likes on private posts. Qualification remains open; no tests or deployment claimed.
- Follow-up status: corrected the controller's Elixir comment syntax; `mix format` completed successfully for the new controller and its test. The earlier missing-`Ecto.Query`-import warning is withdrawn. The NeoDB candidate still has no ExUnit qualification or deployment because the known Windows `:captcha` dependency build fails before test discovery.
- Bonfire component commits `1fffe8bb49d4de030f73c22799e299bf8b4cd4c6` and `2d2c9ae5b434417f5a1b9488ad1d0566400385e5` reviewed: the shared AP Block constructor should not decide which directional Follow edge to destroy; Bonfire makes follow severance and remote disclosure an explicit adapter/user choice. Local `CommonAPI.block/2` delegates to the common pipeline, whose SideEffects handler is labelled for both unfollow and block. Need a focused audit of exact direction, persistence and Undo behavior before changing semantics. No block behavior changed; linked-component owner remains open.
- Bonfire `bd8947c729de2cd1bae6176a07ddb7f566b7da6f` reviewed: adds a staged multi-facet feed editor for people include/exclude, hashtags, instance domains, and media. Local native-feed tests show hashtag normalization/capping and media filtering already exist; the current tested filter contract has no people or specific-instance facets. The missing facets are a real FE/BE opportunity, not closed by the existing tag/media overlap; the Bonfire linked-component comparison remains open.
- Bonfire `c00d9c34d0f314cd5be5670fd641737593e45858` tag normalization is already covered locally with stronger bounds and canonicalization. Its instance-domain helper is relevant only if the specific-instance facet is added; do not copy its permissive `contains dot` validation as a domain-security check.
- Bonfire ActivityPub `1fffe8bb49d4de030f73c22799e299bf8b4cd4c6` and federation `2d2c9ae5b434417f5a1b9488ad1d0566400385e5` reviewed. Their no-implicit-follow-teardown behavior is tied to Bonfire ghost/silence boundaries. Do not transplant it into the ordinary Mastodon-compatible Block endpoint; optional quiet-block product behavior would need separate design and interaction tests. No code change or component-window closure.
### Matrix continuation 2026-10-18 05:57:57Z
- Fedify cf8ce465d845cb018d3e3b79a67730c40681aa0c reviewed. The patch adds a public-audience default and audience-signature authorization for FEP-ef61 portable object gateways. This BE does not expose that gateway: its identity contract rejects p:/p+ef61: object IDs and returns 404 for /.well-known/apgateway/.... No direct code port is applicable. Keep this row's formal matrix disposition open until the authoritative ledger is reconciled; no count changed.
- WordPress ActivityPub 24b06ea28bbee89a460b7d52664b381d718997ff reviewed. Its site/blog actor must check per-object capabilities in addition to ownership for C2S Add/Remove/Update/Delete/Undo. This BE's C2S route binds the actor to the authenticated account; local Update validates persisted ownership and immutable attribution, Delete uses centralized privilege/author/group authority, and Undo requires the saved activity actor. Existing contract tests cover other-account and elevated-role non-impersonation. No WordPress site-actor equivalent or source port identified; tests were inspected but not rerun in this Windows environment.
- Bonfire follow-graph patch 3fa614a25bcae5f420063f7687c5382d2695c677 remains unreviewed at patch level: GitLab returned 403 and the guessed GitHub mirror returned 404. The official Bonfire changelog's separate boundary-query optimization is not evidence for this exact patch. No equivalence claim or count change.
- Dot remains owner of protected migration operations. No guardian, supervisor, timeout, stats, or migration DDL controls were touched.
### Pixelfed follow-up, 2026-10-18
- Reviewed Pixelfed commit b68cc2c (prevent og:image from exposing sensitive post media). Local Open Graph and Twitter-card providers already suppress the post attachment and use the profile avatar fallback; Schema.org omits associated media. Focused tests assert these behaviors, so no source change is needed.
- Reviewed Pixelfed commit 75a85ea47522b3279b84b868f7d00570ca96a4fc (follow-feed backfill and privacy filtering). The local backfill worker has an ActivityPub side-effects enqueue site, with no matching enqueue in account unblock/unmute paths. The worker's accepted-follow/visibility gate remains unverified, so keep this audit item open rather than claiming parity.
- A Pixelfed story-interaction advisory does not map directly: the local router has no story API routes. No story-specific port is warranted.
- Matrix totals remain 1,217 closed / 195 open / 1,412 total.

### Pixelfed hashtag insert follow-up, 2026-10-18
- Reviewed Pixelfed v0.14.4 item #7508, which switches hashtag creation to a conflict-safe first-or-create operation.
- Local single-tag insertion already uses PostgreSQL ON CONFLICT against the unique hashtags.name index. Bulk insertion normalizes, deduplicates, and sorts names, uses INSERT ... ON CONFLICT DO NOTHING, locks the surviving rows, and retries a concurrent-prune race once.
- Added an idempotency regression test for repeated case-normalized single-tag inserts in both the worktree and canonical BE. It covers the conflict path, not a simultaneous multi-connection race. Runtime behavior is unchanged; no deployment is needed.
- The focused test was not rerun because the prior Windows test attempt could not compile the native majic dependency, which requires arpa/inet.h.
- Matrix totals remain 1,217 closed / 195 open / 1,412 total.

### Pixelfed counter-path follow-up, 2026-10-18
- Reviewed v0.14.4 items #7492 (atomic reply count) and #7493 (invalidate follower/following count caches when accepting a follow request).
- Local reply-count helpers issue targeted database update queries rather than loading a counter into application memory and saving a stale value. This matches the atomic-update principle. The exact null-valued counter edge and its focused regression coverage remain unverified; do not close that part yet.
- Local follow-relationship updates invalidate user and following caches, refresh follower and following counts, and stream the resulting relationship. Existing tests cover accepted and pending relationship states, but the acceptance-specific refreshed-count assertion was not found in this search. No runtime change made.
- Matrix totals remain 1,217 closed / 195 open / 1,412 total.

### Pixelfed reply counter follow-up, 2026-10-18
- Reviewed Pixelfed v0.14.4 items #7492 (atomic comment/reply count) and #7552 (null reply-count increment).
- Canonical BE updates the stored ActivityPub JSON counter in a single SQL statement, uses COALESCE to treat absent/null values as zero, and clamps decrements at zero.
- Added a focused regression test for increments from both a missing and explicit null repliesCount in the worktree and canonical BE object tests. This is source/test parity work only; runtime behavior is unchanged.
- Test execution remains unverified because the known Windows majic native build blocker requires arpa/inet.h.
- Matrix totals are not recalculated or changed by this disposition.

### Pixelfed notification follow-up, 2026-10-18
- Reviewed Pixelfed v0.14.4 items #7481 (deduplicate concurrent notifications) and #7545 (do not notify a target that blocked the actor).
- Local notifications have a unique user/activity index and an existing one-notification regression test. The shared creation path filters blocked actors before persistence, with an explicit blocked-actor test. No code change was warranted from these two findings.
- This confirms duplicate rows and hidden blocked-mention alerts are covered. It does not establish that every unique-conflict result is treated as an idempotent success; that narrow transaction outcome remains to inspect before closing the full concurrency comparison.
- Matrix totals were not recalculated.

## 2026-10-18 Pixelfed v0.14.4 follow-up
- Reviewed upstream #7514 (2a5c8f45ec5f0ca82f9d980c622e5ff94209c5ec): Pixelfed's NodeInfo crawler reused delivery timeout columns. Local BE keeps metadata refresh throttling separate from federation delivery failure accounting and has an independent reachability probe/recovery path; no migration or delivery-state port is justified. Preserve the recovery distinction when changing metadata workers.
- Reviewed #7521 (49ea93483893195bc862a0e06e12c6ec7a51f1ec): local account deactivation already deletes user OAuth tokens and authorizations; `Token.create/exchange_token` lock and recheck the current account row, with regression coverage proving another user's token is preserved. No code change.
- Reviewed #7534 (e6e6ea3963f7694071595c499155e046aa60c7bc): Pixelfed's go-private workflow can bulk-remove existing followers. Local account privacy does not implement that workflow; the inspected bulk deletion is expired mute cleanup and explicitly invalidates relationship cache. No direct behavior port.
- Reviewed #7539 (e7a9135472f753d4e7f3cb676b4bd84b7d009080): Pixelfed's separate User/Profile linkage and orphan-recovery case does not match Pleroma's unified user/actor record model. No direct port.
- Reviewed #7549 (534c0e469565bafe97497b0db3ce6456842cbfab): gallery collection rows with explicit order values do not map to the Mastodon list or ActivityPub featured-collection contracts. No code change; retain for formal queue reconciliation.
- Reviewed #7557 (c8a15da0814289340ba593a44b42c35050504072): local ActivityPub object updates use key presence to apply explicit null for `location`, replacing the old value rather than ignoring the removal request. No runtime change; focused serialization coverage remains a possible follow-up.
- #7563 fully-qualified username normalization was patch-screened only; local route/FE parity remains open. #7569 is a Vue collection-modal helper change with no direct component match confirmed; leave open rather than infer parity.
- No source, FE, changelog, database, or production changes in this slice. Matrix aggregate remains 1,217 closed / 195 open / 1,412 pending formal row reconciliation. Dot migration ownership/handoff remains separate; no protected controls or DDL touched.
## Pixelfed #7557 local regression guard
- The canonical `test/pleroma/object/updater_test.exs` contained an explicit quote-withdrawal test absent from the worktree copy. Preserved that test in the worktree and added an Event `location: null` withdrawal regression to both files. The test exercises the existing update path, which distinguishes a present null key from an omitted field, and asserts prior Place coordinates are no longer retained.
- Exact changed files: canonical BE `test/pleroma/object/updater_test.exs`; worktree `pleroma/test/pleroma/object/updater_test.exs`. Runtime source unchanged. No FE or changelog edit. Tests not run in this batch; existing Windows native dependency limitation remains. Matrix total unchanged pending formal reconciliation.
## Pixelfed #7563 fully qualified local account route
- Traced the FE `/:username` profile route into `useAccountLookup`, which passes the route value to `/api/v1/accounts/lookup` unchanged and URL-encodes it. A read-only live GET confirmed that a local handle qualified with the instance domain resolves to the same local account. The backend's existing account-lookup tests covered bare local and remote-qualified handles but not local-qualified handles.
- Added a regression case to the existing account-lookup test in both canonical BE and worktree copies, qualifying a local account with `Pleroma.Web.WebFinger.domain()`. Runtime BE and FE are unchanged; test not run in this batch. This closes the behavior question while retaining the test qualification status as pending.
### 2026-10-18 continuation: statistics projection synchronization
- Synchronized the canonical bounded statistics projection, its native projection module, and three focused cache/lifecycle/protocol-origin regression suites into the working BE tree.
- Canonical BE was already the source of this implementation; both BE changelogs now describe the same behavior.
- No migration DDL, block-synchronization table, guardian, supervisor, live service, FE source, or deployment control was changed.
- Matrix ledger remains 1,217 closed / 195 open / 1,412 total; no batch was marked closed by this synchronization.
- Pixelfed FEP-044f source-delete revocation delivery ordering remains an open follow-up pending a narrower local path review.
### 2026-10-18 matrix latest-head cohort and Fedify #1299
- Sampled current branch heads from the authoritative matrix coverage list for 20 GitHub-hosted projects. Current snapshots: Pixelfed 94ec1cc6933d326afd6d0e97c12e65248fc10f82; Fedify 756933d07ed00530bfadf73e176563dcdeb4a7ed; WordPress ActivityPub 6e1a605267cfd108d68dc2f8714668386dd3f234; Mastodon 7f90e0fd72457065096d13cdcbfd0713c88de933; Discourse 630b787ebdedf7a2357b336ced427d3af60c98c2; BookWyrm 1c11bb8d2360e90b6a1d8d8b99261b2a89e427e8; Manyfold 1571b8dc69d670f667b1dafd12f25077f2ce8488; NeoDB 5a6fd10bd628707299cfefbab74d55f4c6faaadd; Misskey 70ac647faa6e131ed75bc54183c63914fc69d7e6; Ghost ActivityPub 102cd300ec1b219c8ac4ff623225bdee0b0ee477; Bonfire 7bea2f70f9430e47cd79398591573a703ca319b9; Lemmy fc640cf86a130bc897d83dbd06d84c3c7d9b16e3; NodeBB 084dfd270c33a1dc0d22ac5faac2b1a9eb344262; WriteFreely 5d1bc057e86aafb6888bf301376b46ea5e0620e7; PeerTube 1e499b13d1ef16d1be2b2707b3e09f750764c43f. Mitra, Hubzilla, GoToSocial, Funkwhale, and Gancio returned GitHub API 404 for the matrix's recorded mappings and remain unverified here.
- Fedify PR #1299 merged as `756933d07ed00530bfadf73e176563dcdeb4a7ed` on 2026-10-17; constituent commit `ae36326a317b3782fcc80497610dadcbecab9ffe` is titled “Check contexts linked from context documents.” The PR separates authenticated-principal evidence from the declared actor, constrains actorless FEP-7aa9 FeatureRequest handling, snapshots JSON-LD interpretation for queued work, adds a queue-size fallback, and resolves interaction-control collections from their authoritative IDs with one attributable owner. Current canonical BE maps verified HTTP-signature identities to declared actors for ordinary signed activities; the actorless FeatureRequest path derives the missing actor only from the verified direct signer after exact web-origin matching, and the validator limits the accepted target. No additional code change is justified for the existing local-actor workflow. Revisit authoritative remote collection ownership if portable interaction objects are added.
- Added exact HTTP(S) origin comparison (scheme, case-normalized host, effective port) before deriving the actor, ported canonical activity-ID/actor host validation into the working tree, and added same-origin mismatch regression cases to both BE test trees. Both changelogs updated. Focused tests remain unrun because the known Windows native `majic` dependency requires `arpa/inet.h`; no live deployment.
- WordPress ActivityPub #3902 was patch-screened: its anchored well-known route fix prevents prefix routes from claiming nested OAuth issuer paths. Local exact-route behavior has not yet been inspected, so no parity claim or code change.
- Other listed heads were identified but their implementation patches were not reviewed in this cohort; translation, dependency, test, and merge-only subjects are not counted as substantive audit dispositions without patch inspection.
- Matrix remains 1,217 closed / 195 open / 1,412 pending formal row reconciliation. No migration or protected Dot-owned controls touched.
### 2026-10-18 continuation: seven-day matrix patch screens
- WordPress ActivityPub #3902 was patch-reviewed: its exact `/.well-known` rewrite anchors prevent prefix capture, and its excerpt generation now respects WordPress content filters while restoring global post state. Pleroma's corresponding well-known endpoints are exact Plug routes, not prefix rewrite rules; the filtered-excerpt hook has no direct equivalent in this backend. No runtime port selected.
- Hollo #673 was patch-reviewed for request streaming, shutdown coordination, static-file path/symlink checks, conditional responses, and forwarded-header normalization. Our endpoint already bounds parser body length and uses Plug.Static; the BE does not consume `X-Forwarded-Host` as an application override. No safe direct runtime port selected in this screen; transport/lifecycle parity remains an audit item.
- Friendica #16350 separates Diaspora GUID retrieval from dispatch to avoid retrying a second origin after a fetched payload is rejected. Our native Diaspora bridge does not fetch missing GUIDs in its receive path, so this specific double-dispatch path is absent; no port selected.
- Nostr NIP-01 #2504 clarifies that present-but-empty filter arrays match nothing. `Pleroma.Nostr.Protocol` already implements that distinction for IDs, authors, kinds, and tag filters. Added mirrored regression coverage in both backend trees; runtime behavior unchanged.
- ActivityPods 3a65fa06d3 and the remaining current-head sample are not counted as audited dispositions until their local UX/protocol equivalents are patch-reviewed. The seven-day sample is not a complete audit of every commit across all matrix projects.
- Matrix aggregate remains 1,217 closed / 195 open / 1,412 pending formal row reconciliation. Dot-owned migration, guardian, supervisor, timeout, and DDL controls remain untouched; no deployment performed.

### 2026-10-18 continuation: non-GitHub matrix host correction and patch screen
- Corrected the source-host assumption for several matrix entries: Forgejo and PieFed publish on Codeberg; Gancio and Hubzilla document Framagit repositories; Sharkey is on activitypub.software; Funkwhale is on its project GitLab; WAFRN's canonical repo is on Codeberg. GitHub API 404s for these mappings are not evidence of inactivity.
- Queried the latest seven-day commit per reachable project from 2026-10-11 through 2026-10-18. Candidate heads included Forgejo c85bf03a53 (media type parameter matching), PieFed 3c6a4afcd0 (remove fediverse.observer dependency), WAFRN 0e1d009ac1 (styling), Gancio 79765258b1 (dynamic application actor ID), Hubzilla 90abe13067 (root-item query simplification), Sharkey 752a392d3b (Node version maintenance), and Funkwhale 5a324385ba (translation). This is a latest-head sample, not a complete enumeration of every commit in the seven-day interval.
- Patch-reviewed Gancio 79765258b1: application actor URL values are now computed from runtime settings rather than captured at module import. Local NodeInfo `application_actor_links/0` constructs the href from `Endpoint.url()` at request time, so the stale-value failure mode is already avoided; no port.
- Patch-reviewed Hubzilla 90abe13067: replaces a verb exclusion with a root-item identity predicate for its channel query. Our group/status timeline uses ActivityPub reply ancestry and separate scoped queries, so this SQL condition is not a direct port. No behavior change selected.
- Other newly sampled commit heads remain patch-unreviewed and open. Do not close their matrix rows based on titles or one commit per repository.
- No new runtime change, FE change, or release changelog entry in this screen. The only code-tree delta this continuation is the mirrored NIP-01 regression test already recorded above. Matrix aggregate remains 1,217 closed / 195 open / 1,412 pending formal row reconciliation. No Dot-owned migration/guardian/supervisor controls touched; no deployment performed.

### 2026-10-18 continuation: Wanderer private ActivityPub record disclosure
- Wanderer v0.19.3 release notes disclose anonymous IDOR reads of private trail/comment ActivityPub URLs. This is a high-priority cross-project security lesson, but the upstream code diff is not yet audited and the Wanderer commit row remains open.
- Local `ActivityPubController.object/2` calls `Visibility.visible_for_user?/2` before rendering `/objects/:uuid`; the Flohmarkt item endpoint also applies the visibility guard. Existing tests cover local-only visibility but did not explicitly pin direct-message object URL behavior.
- Added mirrored controller regression coverage: direct-message objects return 404 to anonymous and unrelated users, and remain readable to the addressed recipient. This is test-only; runtime code and release changelogs are unchanged. Tests not run in this environment due the known native `majic` dependency blocker.
- No deployment, database, migration, guardian, supervisor, or timeout changes. Matrix aggregate remains 1,217 closed / 195 open / 1,412 pending formal row reconciliation.



### Audit continuation 2026-10-18 12:50:57 UTC UTC: Wanderer privacy and stats parity

- Official Wanderer release notes disclose GHSA-9qg7-jr2x-prvh: anonymous IDORs on ActivityPub trail/comment fetches, fixed by authorization checks. The newer changelog also records private-record read/write enforcement and filtering of related records the caller cannot view (PRs #1223, #1232, #1238). Local ActivityPub object fetch already applies `Visibility.visible_for_user?/2`; regression coverage for a private object now checks anonymous, unrelated-user, and intended-recipient outcomes in both the working and canonical BE test trees. Broader nested/related-record render paths remain unproven and are not being called closed.
- NIP-01 empty-filter behavior is already implemented locally; regression coverage was added in both BE trees. These additions are test-only; no runtime or FE change and no changelog entry is appropriate yet.
- The working and canonical `lib/pleroma/stats.ex` files have identical line content (362 lines); there is no separate stats source delta to merge in this pass. Keep the existing stats work in the candidate; its qualification and live deployment state remain unverified here.
- Focused BE tests were not rerun in this continuation because the known local native `majic` dependency requires `arpa/inet.h`, unavailable in this environment. The new tests therefore remain unqualified.
- No source deployment or production restart was attempted. Dot''s migration/guardian boundary has no handoff receipt; guardians, supervisor, timeout controls, and migration DDL remain untouched. No matrix owner closure or count change recorded.

## 2026-10-18 matrix audit continuation

- Reviewed BookWyrm v0.9.3 changes: inactive follower/following filtering remains pending direct comparison with the canonical relationship query; do not mark closed until confirmed.
- Reviewed PeerTube release changes: missing-`sharedInbox` delivery already falls back to actor inboxes; the critical Update actor/object identity issue is guarded by `ActorProfile.owned_by?/2` at the mutation boundary with a mismatch regression test. No duplicate patch added.
- Mastodon's account-deletion preview-card join cleanup has no direct equivalent: canonical BE stores URL-keyed rich-media cards and has no per-status preview-card join table.
- Implemented Gancio-inspired event timezone propagation across FE creation and BE Event create/update serialization; no migration or guardian/supervisor changes.
- FE focused event workflow: 7 tests passed. BE focused builder test was blocked before app compilation because Windows could not execute `uname` for the `:gun` erlang.mk build. No code-failure conclusion.
- No matrix row count changed; the current ledger remains 1,206 closed / 206 open / 1,412 total pending row-to-commit reconciliation. No Dot handoff received; deployment/migration boundary remains untouched.

### Supplemental exact patch review: snac2 `f12039c6817ce297bd3380ffa9116a1d5587a850`

- Reviewed the upstream patch from the Codeberg API on 2026-10-21. It defers inbound object handling when the HTTP key owner differs from `attributedTo`, then places a successfully fetched object on snac2's user timeline.
- No runtime port: Unfathomably already binds a verified signature key owner to the envelope actor and marks a mismatching signer invalid; object validation separately rejects a mismatching `attributedTo` and cross-origin object ID. Existing focused regression cases cover these boundaries.
- The timeline insertion is coupled to snac2's deferred object-request queue. Copying it without that trust transition would risk placing a fetched object into a user's timeline without the accepted activity context. Do not port independently.
- This closes only this SHA's patch review; it does not close the remaining current-head or historical matrix joins. No source, changelog, tests, build, or deployment changed.
### Supplemental exact patch review: Mastodon `c9f4bb23ea528f7613adb81356848a22a60af0ea`

- Reviewed the upstream composer-close patch from 2026-10-19. Mastodon marks upload requests as changed and prompts before unload.
- Adapted the useful behavior to Unfathomably FE's local draft-recovery contract: an active media upload now triggers the existing `beforeunload` warning even when draft text was saved, because the in-flight file transfer itself cannot be restored. Drafts successfully saved locally still do not trigger an unnecessary prompt.
- Updated `src/features/ui/util/compose-draft-recovery.tsx`, added a focused pending-upload lifecycle case in `src/features/compose/editor/draft-lifecycle.test.tsx`, and recorded the behavior in `CHANGELOG.md`.
- Source and regression case were written; no test, build, lint, or deployment was run in this batch.
### Supplemental exact patch review: Mastodon `a7e88534b8b392029730670f4374155bfeb855ff`

- Reviewed upstream PR #41222's column-settings repair. The local public feed already used `onlyMedia` in both stream filtering and pagination but exposed no control; its language selector was also passed to a hidden header.
- Adapted the workflow in FE: the public feed now renders its shared column header with a themed, accessible `Media only` toggle and the supported language selector. Added a focused UI regression case for the toggle's accessible state and setting dispatch.
- Updated FE `CHANGELOG.md`. Test/build/lint/deploy remain unrun; no BE change was needed.
### Supplemental candidate review: PeerTube, BookWyrm, and Manyfold heads

- BookWyrm `981975e4f93f0af4c2e34cd979234437239bc6e1` handles missing default editions in suggestions; local catalog normalization already returns safe empty edition data and validates ISBNs. BookWyrm `7087253552116a2588020becd5b3bc1fb3ad2161` redirects deletion from a status detail page to its book/native destination or author profile; the FE already leaves the detail route for `nativeActivityResolutionPath()` (profile fallback) and restores it when deletion fails. No additional port.
- Manyfold `76803741bcf5ab36f74a4151932c683f887b7243` hides file-content editing unless a MIME handler exists. Local native editors are optional per object family and expose registered editor controls, but the file-handler workflow is not a direct equivalent. No patch taken.
- PeerTube latest code head `8788b1ad5a1409871bd26224f741b737165dc809` is titled as an RTMP stream-id-zero crash fix; patch-level review remains open. PR #7802 (`172d446209c941e4c29b18df6173cc8ea704c45e`) and PR #7825 (`5a497906d73a8d7b2f733c4062ea5fe737df610c`) were screened for their video-category/live preferences and scheduled-live SQL/config behavior, but their full patch transferability review remains open because they span PeerTube-specific settings, API/storage models, and scheduling.
- Funkwhale's official GitLab API returned HTTP 502 and the commits page was inaccessible to the browser fetcher; that lane remains pending, not classified as no-op.
### PeerTube patch dispositions (2026-10-21)
- `8788b1ad5a1409871bd26224f741b737165dc809` (Fix RTMP crash with stream id = 0): reviewed the bundled `node-media-server` patch. It fixes RTMP ingest-session handling for protocol stream ID 0 and cleanup of player/publisher sessions. Unfathomably does not implement RTMP ingest, so there is no corresponding runtime path to port; keep this as a platform-specific no-port, not a generic federation fix.
- PeerTube PR #7802, merged head `f93df6de4292741d5e66a6a4478f4a771d87c7bd` (account-level Browse Videos defaults for categories and video types): official patch reviewed. Unfathomably's video-discovery UI has category filtering and live-video metadata, but the user-preference mapping is not yet fully assessed. Keep transferability open; do not count as reviewed/closed.
- PeerTube PR #7825, merged head `bcb1372db62c62b6e8a5ee52a60bf97a14ab57d8` (admin setting for showing scheduled lives in Browse Videos): official patch reviewed. This controls PeerTube's own server browse query, while Unfathomably's surface is federated discovery and already represents scheduled-live metadata. No direct port identified; retain the user-facing scheduled/live filter question with #7802 until assessed together.


### GoToSocial current-head review (2026-10-21)
- Current official Codeberg history was retrieved through 2026-10-19; the obsolete GitHub location returned 404. Reviewed exact patches: `d02dc1533a89aa71aed9235ececfc6676795693f`, `49d891062d746a17654f364b3b914b72bd393104`, `15c856abd268c66dca2ba2d12d5d6d197436f66d`, `bd5a35545679845f1873f2409a69da6fb35eff8b`, and `79562b78220d91c9d57cb53b93dfbeaf10e7ac65`.
- `d02dc153`: only guards JSON pretty-printing in GoToSocial's admin AP-URL debug page; no equivalent response formatter identified here, and no broad JSON parsing changes inferred from it.
- `15c856ab`: requires the correct session identity class for fully authenticated versus MFA-pending web sessions. Pleroma uses a separate short-lived `Pleroma.MFA.Token`; the OAuth controller exchanges a normal access token only when MFA is not required, so the exact session-key defect does not map directly.
- `bd5a3554`: relaxes GoToSocial split account-domain/subdomain validation to a warning. This codebase has no separate account-domain setting to relax.
- `79562b78`: computes attachment response content metadata after recache/reprocess. The inspected local media-preview path sends the final processed binary through `send_resp`, so this stale-size failure is not present in that path; other media paths are not covered by this disposition.
- `49d89106`: the search endpoint patch uses typed search paths and cursor pagination while adding FTS backends. A concrete transferable behavior was implemented: after trimming, blank combined Mastodon searches now use existing empty result arrays instead of invoking account/status search backends. The broader FTS/backend and pagination changes remain unported and require separate comparison.
- Funkwhale canonical GitLab remains inaccessible for current history: API returns 502 and commit-feed/raw routes return an anti-bot page. The available GitHub copy ends in January 2025 and is stale, so it is not used as current upstream evidence.


### Mastodon and BookWyrm current-head review (2026-10-21)
- Mastodon main history was retrieved through 2026-10-21. `a7e88534b8b392029730670f4374155bfeb855ff` (missing Media only control) is already adapted in the FE public feed in this audit batch. `caef1b44416e6ae0ffd91cff10b3d37359178402` (initial-text baseline for a discard modal and centralized focus setup) depends on Mastodon's redesigned composer dirty-modal flow; no equivalent discard selector was found in our Compose feature tree, so no reducer transplant was made. `56c2f5ed2bda2aab316d05acf4d58948a58f97fa` adds a Discovery column only to Mastodon's /deck multi-column layout; this FE has no corresponding layout/routes, so no direct port. `ff9c250ca6fa7acdf73330f8824c4f9b35d89582` guards a media hotkey against an immutable/plain-object shape mismatch and missing IDs; our two status hotkey paths already guard absent statuses/attachments and use their respective Immutable-list and API-array shapes.
- BookWyrm PR #4137 merged head `4ea6f678bee12721b88b498820b0cccdb95a5868` removes the actor/user field from Series catalogue objects but retains actor ownership on SeriesBook membership. Local BE classifies Series as actorless catalogue data, resolves SeriesBook entries, and FE already orders and links those entries; the behavior is already represented, so no duplicate change.
- BookWyrm PR #4221 merged head `f62274133743719b86cfb6a906149e1fe8d80598` suppresses duplicate-scan/broadcast work for derived edition-rank-only updates. This is tied to Django save signals and the BookWyrm duplicate-scan model; no equivalent trigger was established in our explicit Oban enqueue paths, so no broad queue change was made.
- The latest BookWyrm dependency-only aiohttp bump has no analogous dependency in the Elixir BE/TypeScript FE and is not a port candidate.


- BookWyrm PR #4222 merged head `15323d157497ed2d79b103b577ba508c6d82a853` adds editor attribution for Work/Edition/Series catalogue changes and displays it on the Series editor. The local book workflow assessed here is catalog lookup plus per-user reading/shelf activities, not a shared BookWyrm catalogue editor; no equivalent attribution surface was found, so no direct port was made.


### Mobilizon security/federation review (2026-10-21)
- Canonical Mobilizon source resolves to Framagit project `kaihuri/mobilizon`; reviewed current 2026-09-30 head commits and exact diffs.
- Commit `25a9304d99ae2904ad82fe0b309f876d53117b11` moved theme initialization out of an inline script for CSP compatibility. This exposed a direct local defect: the ActivityPub embed template had both an inline sizing script and an inline sensitive-media `onclick` despite the self-only default script policy. The template now loads a dedicated same-origin child sizer; parent and child exchange only height/id messages, the parent checks the source iframe and numeric height, and sensitive-details resizing uses a toggle listener. Changelog updated.
- Commit `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` restores Mobilizon's database field migration for its `todos_url` actor property after removal broke federation. This is a Mobilizon-specific actor extension/column and has no corresponding local actor field; no port.
- Commit `1bf5107a027066fddb4117c60fd5850c643ae2fb` contains dependency/TZ data changes and updates the actor fixture's unavailable avatar/header URLs to null; no direct runtime behavior port identified from the reviewed diff.
- Commit `b00757c22341e829270de39673cc4df52e7b1c20` raises timeouts and adds bounded retries to Mobilizon's dedicated remote-media downloader. Our media preview path has a separate bounded timeout and fallback model; the retry policy is not copied wholesale because it could multiply latency and network load on browser-facing fetches.
