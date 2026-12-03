<!-- Unfathomably: UPSTREAM_MATRIX_PEER_MEDIA_2026-10-02.md -->
# Peer media, profile-link and reaction review

Frozen window: 2026-09-22T13:59:07Z through 2026-10-01T00:00:00Z exclusive.
This checkpoint reconciles four Mobilizon, nine snac2 and seven Sharkey commits.
It is not completion of the matrix or its final security and browser gates.

## Implemented and qualified

- Resolve relative HTTP Link backlink targets against the final response URL.
- Reject Link assertions whose anchor identifies a different page, host or
  fragment. Keep valid independent header and HTML backlinks usable.
- Preserve exact profile matching, credential-free HTTP(S) targets, bounded
  fetching and the existing quoted-comma tokenizer. Do not fetch Link targets.
- Add malformed EmojiReact regression coverage for missing, empty, whitespace,
  invalid-string and non-string content. Existing runtime validation already
  rejects these inputs; this is coverage, not a new reaction feature.

Sharkey's header support inspired the backlink assessment, but Unfathomably
already supported Link headers. The new changes address context and relative
targets rather than claiming header support as a newly introduced feature.
The context rules are documented by [RFC 8288](https://www.rfc-editor.org/rfc/rfc8288.html).

Qualification: 22 affected tests passed; affected format check and strict
production compile passed. The isolated database was pleroma_discovery_test.
Qualification uses complete canonical lib and test inputs, not the deployment
allowlist: build assets, test helpers and authentication modules must not be
omitted because they are unchanged or contain the word secret in a filename.
Failed setup and fixture diagnostics remain in the checkpoint evidence.

No frontend change or rebuild is required by this batch. The previously
qualified route-import frontend is preserved, not replaced by an older build.
Deployment status is recorded separately by each live-node checkpoint.

## Findings still open

- Mobilizon media timeout/retry changes: evaluate transport budgets; do not
  blindly copy five immediate retries or raise every timeout.
- Mobilizon legacy todos_url migration: assess retained actor compatibility
  without inventing an unsupported native to-do workflow.
- Mobilizon dependency update: complete lockfile and security qualification.
- snac2 quote-fetch logging: assess local queued-fetch observability first.
- Sharkey incoming renote-mute migration: assess local reblog-mute preservation.
- Sharkey clocks and input sizing: the local relative timestamp already uses
  adaptive timers; the wider input-layout and prop-update assessment is open.

Peer translation, release-note and socket-configuration-only commits do not
justify copying peer-specific settings into this application's Ecto/HA setup.
The three Russian translation patches have identical effective diff hashes;
their merge envelopes are recorded without counting additional improvements.

## Commit dispositions

The isolated test environment also reports missing TzWorld timezone data.
These non-geographic tests do not qualify geographic lookup behavior; the
dataset warning remains evidence for the final environment and full-suite gate.

| Project | Primary commit | Disposition |
| --- | --- | --- |
| Mobilizon | [ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4](https://framagit.org/kaihuri/mobilizon/-/commit/ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4) | `legacy_actor_todo_field_assessment_open` |
| Mobilizon | [121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a](https://framagit.org/kaihuri/mobilizon/-/commit/121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a) | `dependency_security_qualification_open` |
| Mobilizon | [b00757c22341e829270de39673cc4df52e7b1c20](https://framagit.org/kaihuri/mobilizon/-/commit/b00757c22341e829270de39673cc4df52e7b1c20) | `media_transport_budget_assessment_open` |
| Mobilizon | [f2590486f6ee056f01fa05412a16f9a08c65357e](https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee056f01fa05412a16f9a08c65357e) | `reviewed_peer_release_metadata_only` |
| Sharkey | [631f2f394539b5ccdb658e18cfb01b0484d0498b](https://activitypub.software/TransFem-org/Sharkey/-/commit/631f2f394539b5ccdb658e18cfb01b0484d0498b) | `local_rel_me_context_and_relative_targets_qualified` |
| Sharkey | [172606781ba35a2c6cd9f149fe1bb639b17297c8](https://activitypub.software/TransFem-org/Sharkey/-/commit/172606781ba35a2c6cd9f149fe1bb639b17297c8) | `reviewed_peer_unix_socket_configuration_docs_only` |
| Sharkey | [16d5500e233ac26e9e34992c631082441a32cedd](https://activitypub.software/TransFem-org/Sharkey/-/commit/16d5500e233ac26e9e34992c631082441a32cedd) | `reviewed_peer_unix_socket_configuration_docs_only` |
| Sharkey | [ff80524441a22e06b9290bcd213b768f440c796a](https://activitypub.software/TransFem-org/Sharkey/-/commit/ff80524441a22e06b9290bcd213b768f440c796a) | `reviewed_peer_unix_socket_configuration_docs_only` |
| Sharkey | [2f1b726a80e0db8b5aa6273afb69c578882c1481](https://activitypub.software/TransFem-org/Sharkey/-/commit/2f1b726a80e0db8b5aa6273afb69c578882c1481) | `clock_and_input_layout_assessment_open` |
| Sharkey | [cfbac4c54f042120efe4568c691078fe768cb16f](https://activitypub.software/TransFem-org/Sharkey/-/commit/cfbac4c54f042120efe4568c691078fe768cb16f) | `incoming_reblog_mute_migration_assessment_open` |
| Sharkey | [970f4ed4e02bafc70a44063450203f369cb337ec](https://activitypub.software/TransFem-org/Sharkey/-/commit/970f4ed4e02bafc70a44063450203f369cb337ec) | `reviewed_peer_unix_socket_configuration_docs_only` |
| snac2 | [80c1a1456731f0d16b49059ef6443bd76e613359](https://codeberg.org/grunfink/snac2/commit/80c1a1456731f0d16b49059ef6443bd76e613359) | `reviewed_peer_translation_only` |
| snac2 | [61646fd067bfebdc681f3bbef8df74e495dbcef8](https://codeberg.org/grunfink/snac2/commit/61646fd067bfebdc681f3bbef8df74e495dbcef8) | `existing_emoji_validation_regressions_qualified` |
| snac2 | [6e951474c29932fb9cf5ad3e5def86f54225a460](https://codeberg.org/grunfink/snac2/commit/6e951474c29932fb9cf5ad3e5def86f54225a460) | `reviewed_peer_release_notes_only` |
| snac2 | [c5e73cf2d829a122ee9c659069476a77e42853b7](https://codeberg.org/grunfink/snac2/commit/c5e73cf2d829a122ee9c659069476a77e42853b7) | `reviewed_duplicate_russian_translation_merge` |
| snac2 | [2f4ff03e1c84d72d6bb579453bcab3f5efbb466b](https://codeberg.org/grunfink/snac2/commit/2f4ff03e1c84d72d6bb579453bcab3f5efbb466b) | `reviewed_duplicate_russian_translation_merge` |
| snac2 | [50be098f2fc00d8b58a97536847b042dbe9ae036](https://codeberg.org/grunfink/snac2/commit/50be098f2fc00d8b58a97536847b042dbe9ae036) | `reviewed_peer_release_notes_only` |
| snac2 | [bf1b72c0f0b96ce5d61710547933b1ca8c44337c](https://codeberg.org/grunfink/snac2/commit/bf1b72c0f0b96ce5d61710547933b1ca8c44337c) | `reviewed_peer_translation_only` |
| snac2 | [1349ce5d83653dd3320a34db3ca2b89521fc09ce](https://codeberg.org/grunfink/snac2/commit/1349ce5d83653dd3320a34db3ca2b89521fc09ce) | `reviewed_peer_release_notes_only` |
| snac2 | [8f6b982d58266bcff1bf767a56f19c356576d9e9](https://codeberg.org/grunfink/snac2/commit/8f6b982d58266bcff1bf767a56f19c356576d9e9) | `quoted_post_observability_assessment_open` |

<!-- end of UPSTREAM_MATRIX_PEER_MEDIA_2026-10-02.md -->
