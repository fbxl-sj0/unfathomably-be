<!--
  Unfathomably BE
  File: docs/UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-09-09.md
  Purpose: Record upstream delta selection, adaptations, and qualification.
  This document is not a claim of complete patch-level review of every commit.
-->

# Federation matrix delta audit ending 2026-09-09

## Scope and evidence

Start from the per-repository checkpoints in the 2026-08-29 audit, not a rolling
seven-day window. The corrected corpus contains **1,767 commit subjects across
53 source units**. Subjects were screened across every unit; selected security,
protocol, media, performance, and workflow patches received deeper review.
This is not a claim that all 1,767 patches were read line by line.

The cursor table below records exact source boundaries. The companion selected
patch ledger records 65 selected commits and concrete dispositions.
The old Iceshrimp.NET registry entry actually pointed to Iceshrimp JS. It is
now identified correctly and the real .NET source is tracked separately.

Four selected Iceshrimp.NET patch endpoints returned login HTML. Their actual
diffs were subsequently recovered by comparing the official contents API at
each commit and parent. Gancio's key-handling patch was also recovered through
its forge API. No HTML response was treated as a successfully reviewed patch.

The Iceshrimp.NET vote, boost, unboost, and notification-read scope fixes match
the existing local write-scope guards. Public peer metadata is an intentional
Mastodon-compatible endpoint here; block-list publication respects MRF
transparency settings instead of adopting Iceshrimp's different policy.
Both FE renderers already distinguish inaccessible from unloaded quotes.
The comparison did expose a missing safe-URL guard in the legacy renderer,
which now uses the same validator as the newer renderer.

## Implemented adaptations

| Group | Area | Upstream lesson | Implementation |
| --- | --- | --- | --- |
| 1 | Group authority | Discourse ActivityPub / WordPress ActivityPub / Owncast | Reject an embedded activity ID owned by one origin when its claimed actor belongs to another. Canonical refetches must retain the claimed actor. Group-owned moderation of foreign objects still reaches ordinary authorization. |
| 2 | Notification query | Pleroma 635bc19ac | Materialize the followed-actor exception array once instead of a repeatedly costed subselect. Keep host normalization and domain-block exceptions. |
| 3 | Compacted polls | NeoDB b9473500d | Normalize a singleton oneOf/anyOf object to a one-element list before embeds_many casting. Scalar malformed choices remain invalid. |
| 4 | Nostr subscriptions | NIPs c3fd9af17 | Accept limit zero as live-only, send EOSE without historical rows, and continue live delivery. Break historical timestamp ties by event ID. |
| 5 | Inactive administrators | Mastodon cbc5aeb50 | Require an active account in the independent admin-role plug. OAuth already checks account activity; this is defense in depth, not evidence of an existing OAuth bypass. |
| 6 | Compacted attachments | Pixelfed 87ed60d67 | Accept an attachment URL expressed as one Link object, including inherited media type. Preserve existing URL validation. |
| 7 | Archive budgets | Misskey 3a77c6ae7 | Bound declared expanded size per entry and archive, and bound entry count before extraction. Existing path/type validation remains. This is preflight, not a streaming-decoder rewrite. |
| 8 | Private replies | Mastodon 28b3695b6 | Add an explicit FE reply action retaining its parent but addressing only the author, without copying group delivery or thread participants. Cover both composer addressing modes. |
| 9 | Quote URL safety | Iceshrimp.NET quote rendering comparison | Use the shared safe fallback URL validator in the legacy status renderer, retaining distinct inaccessible and unloaded quote states. |
| 10 | Disconnected Bluesky sessions | NeoDB e739e4e70 | Treat a removed link during expired-session retry as not linked; do not refresh removed credentials or double-wrap rollback errors. |
| 11 | Deletion credential lifecycle | Lemmy 3543f1e13 | Revoke OAuth access/refresh tokens and authorization codes and close their streams immediately before slow account deletion is queued. |
| 12 | Validation log privacy | NeoDB logging lesson and qualification evidence | Log bounded schema reasons/paths instead of raw rejected bodies, which can contain passwords, tokens, and email addresses. |

New regression coverage targets forged group actors, canonical actor changes,
legitimate group moderation, followed-actor domain-block exceptions, singleton
polls, compacted media links, live-only Nostr subscriptions, stable history
ordering, inactive administrators, ZIP budgets, and private-reply recipients.

ZIP defaults are 10,000 entries, 64 MiB per expanded entry, and 512 MiB total
expanded size. Source configuration can override positive integer values via
`config :pleroma, Pleroma.SafeZip, max_entries: ..., max_file_bytes: ...,
max_total_bytes: ...`. Limits use declared ZIP sizes and do not replace archive
integrity validation, filesystem quotas, or download limits.

## Existing protections and deliberate non-ports

- Mastodon's legacy JSON-LD resource-exhaustion patch does not map to a local
  JSON-LD canonicalizer: forwarded legacy signatures use canonical origin
  refetch and audience/actor checks here, not that verification algorithm.
- Mastodon's blank LDAP-password authentication shortcut is not the local
  authentication model: password verification or successful LDAP binding is
  required. The inactive-admin role check was still strengthened separately.
- NeoDB's shelf ordering lesson is already reflected by ordering shelf entries
  with an ID tie-breaker. Its singleton poll representation exposed a new gap.
- BookWyrm's localized decimal form bug is specific to its Django form path;
  it was not copied into the numeric FE composer.
- Manyfold's signed upload-write URL is a capability, not a public media URL.
  Do not publish it as a remote attachment merely to match that API.
- NIP-78 authenticated application data is not silently enabled by accepting
  live-only subscriptions. This batch does not claim private NIP-78 support.
- Platform-local workflow improvements remain useful candidates, but a patch
  being useful upstream does not establish a defect in our different model.
  Candidates without a demonstrated safe local adaptation remain follow-up.

## Qualification repairs

- Direct replies to public group posts no longer inherit the group, and direct
  replies to protected posts do not copy the entire parent audience. The BE
  preserves explicit authorized addressing and ordinary public group replies.
- API schema validation logs no longer inspect raw error values or metadata.
  They retain bounded reason/path diagnostics while HTTP errors are unchanged.
- The browser-audit cleanup reports process termination failures without
  replacing the original audit error or skipping remaining cleanup.
- Discovery workflow fixtures now distinguish empty pages from failed pages:
  failures remain visible with Retry and Previous rather than silently resetting.
- HTTP response fixtures clear only their own rate-limit cache key between
  independent scenarios; production 429 cooldown behavior remains intact.
- Group reaction fixtures now bind the activity ID and actor to the same origin.
- FE dependency qualification exposed additional advisories. Updated fast-uri
  to 3.1.7, js-yaml to 4.3.2, qs to 6.16.0, colord to 2.10.0, and the deprecated
  isomorphic-dompurify wrapper to 4.2.0. The DOMPurify 3.4.13 pin is unchanged.
  Dependency constraints, deduplication, and recursive advisory checks pass.

## Qualification

Implementation and qualification are complete in the canonical BE and FE trees.

- BE: all 13 test batches passed after the qualification repairs. Batch boundaries
  overlap slightly after new test files were added, so their counts are not
  presented as a unique-test total. Additional focused privacy, session, logging,
  and account-lifecycle checks passed, including the 213-test User suite.
- BE: warning-as-error application compilation, full formatting, strict Credo
  (warnings, TODO/FIXME, consistency, readability), locked/unused dependency
  checks, and strict documentation generation passed.
- BE: Hex security audit passed with the existing documented patched-vendor
  exceptions for Gun/Cowlib. No new advisory exceptions were added; this is not
  a claim that Hex reports no upstream advisories.
- FE: `npm run strict` passed, including 226 test files / 1,070 tests, no-cache
  zero-warning JavaScript lint, style lint, translation consistency, TypeScript,
  production build, dependency constraints/deduplication, and recursive advisory
  audit. Existing dependency peer-range notices are not concealed by this result.
- The 34 changed BE source/test files match the qualified sandbox by SHA-256.
  Live BE runtime files and dependency manifests match the expected pre-audit
  baseline. An older live Nostr test lacks a case already in the canonical tree;
  the qualified version preserves that case and fixes its optional configuration.

## Deployment

Deployment completed on **2026-09-09 at 14:32:28 UTC** on .41. Production
application compilation passed with warnings treated as errors. BE source,
tests, changelog, and audit files were installed from the canonical BE tree;
the qualified canonical FE build was activated after BE health checks passed.

- Service: active/running, active since 14:32:19 UTC, automatic restart count 0.
- Public root and instance API: successful responses.
- Public bundle: `/packs/index-FJfAveNc.js`, HTTP 200 with JavaScript content type.
  Its downloaded, decompressed bytes match the installed bundle:
  `d23931a006c10ebf0a17f99c9cbf1cf60efa16a51eba0db402e439cb5c8ce4ac`.
- FE index SHA-256:
  `67373da6202a15b84062bd46ab8e63bdefe91133080d28e7bbcd83264543f5ea`.
- Scoped rollback archive: 12 MiB at
  `/var/backups/unfathomably/matrix-20260909-20260909T143057Z/rollback.tar.gz`.
  Configuration, uploads, site branding, and older hashed FE assets were preserved.
- The captured post-restart window through 14:33:01 UTC contains successful
  inbox and media requests and no application-level warning/error entries or
  HTTP 500 responses. It also records startup database-client disconnects,
  recovered Damus relay 503 responses, and one remote object access refusal.
  Those observations are retained, not suppressed or represented as proof that
  all possible remote federation failures are resolved.
- No live test posts, follows, or reactions were created.

No complete stock-peer matrix rerun or ten-minute browser soak is claimed here.

## Source boundaries

| Source unit | Repository | Branch | Prior cursor | Collected head | Commits |
| --- | --- | --- | --- | --- | --- |
| ActivityPods | https://github.com/assemblee-virtuelle/activitypods | master | `8e0efd6e4df5e8ddde603f38f0b2d4d726acf516` | `8e0efd6e4df5e8ddde603f38f0b2d4d726acf516` | 0 |
| Bonfire | https://github.com/bonfire-networks/bonfire-app | main | `0290c695568884f688f747d1c2fd190a89e53cc3` | `960caf2d167d42a6cd595d71fe622e4dcc5ac267` | 42 |
| BookWyrm | https://github.com/bookwyrm-social/bookwyrm | main | `5eff335282f3002d6ff441d4319a832aca72ceee` | `19b5f03c2d8cc4f76f33b13b3bd051aac46ad0b1` | 30 |
| Castling.club | https://github.com/stephank/castling.club | main | `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` | `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` | 0 |
| Discourse | https://github.com/discourse/discourse | main | `768a4ed1cd8e6742fe1c1340a9c4ab01318285ec` | `bc203eeadd8f5544a26b88259d48060834c47851` | 345 |
| Discourse ActivityPub | https://github.com/discourse/discourse-activity-pub | main | `bfa925d4b0174223733c4c35aa62025dc4c48fb7` | `160f270952c2dc5e4dec2603401fc30fb2c4962a` | 5 |
| dokieli | https://github.com/linkeddata/dokieli | main | `24237d7c099120100108668b2f0cbcb2f9a3b5f7` | `fcd4cf81aea5941355caf53aa649cfb3f1e284cb` | 62 |
| FediGroups | https://git.ondrovo.com/MightyPork/group-actor | master | `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0` | `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0` | 0 |
| Flohmarkt | https://codeberg.org/flohmarkt/flohmarkt | master | `27f72795ffa34c2f2615ae1e0256d54b47c57beb` | `edcc942610da6c41f7b842cba3da6e1b76dc8b49` | 15 |
| Forgejo | https://codeberg.org/forgejo/forgejo | forgejo | `d92409ab11250558d673a6f75d618b0b1f621f37` | `9cba2e14c625b548c0557df6c349b45529161d9e` | 39 |
| Friendica | https://github.com/friendica/friendica | develop | `ec809e9222fd0420b99a86e0f90a6285efa48de1` | `ec809e9222fd0420b99a86e0f90a6285efa48de1` | 0 |
| Friendica addons | https://github.com/friendica/friendica-addons | develop | `ca420749a8df9cb47182476bc3d71578886886b6` | `ca420749a8df9cb47182476bc3d71578886886b6` | 0 |
| Funkwhale | https://dev.funkwhale.audio/funkwhale/funkwhale | develop | `5e429d881ce1a29913ca7c506a21815b97cd59b8` | `0f1c5cd82cf537b89eef28890dec24ddc98d8366` | 5 |
| Gancio | https://framagit.org/les/gancio | main | `661fa756264616f9978ea4666ac1e26f72483715` | `db63da29b20cf8769d59a9e8c0ea145f7bb6e945` | 15 |
| GoToSocial | https://codeberg.org/superseriousbusiness/gotosocial | main | `79562b78220d91c9d57cb53b93dfbeaf10e7ac65` | `61bda3078715289d8155f99455b645a865a4efa6` | 1 |
| Hubzilla | https://framagit.org/hubzilla/core | master | `ea733fcfdf2973d554363d750ccfd29e1bcb60c7` | `0928f8b9b82289ffb2533b09bd3c5d23b04badad` | 2 |
| Hubzilla addons | https://framagit.org/hubzilla/addons | master | `2a19a43cb6fdf7fe134784de92d005d168f468ab` | `d8d774098c61af126df4d29564555033b6749a23` | 1 |
| Ibis | https://github.com/Nutomic/ibis | master | `ec1e9de87115bf8745f05bde40422c143f3042e8` | `ec1e9de87115bf8745f05bde40422c143f3042e8` | 0 |
| Iceshrimp JS | https://iceshrimp.dev/iceshrimp/iceshrimp | dev | `a1e94a76f388bfc4df1e5a0c8f54e65c79e971f3` | `a1e94a76f388bfc4df1e5a0c8f54e65c79e971f3` | 0 |
| Lemmy | https://github.com/LemmyNet/lemmy | main | `439734dd638a2c06a2f907beab7dcf4646e88f86` | `02659a252fef41c072916b132ad0b0c7b286d3cf` | 2 |
| Manyfold | https://github.com/manyfold3d/manyfold | main | `0d496cae8d1ae951d05e304327848175d7cfb360` | `7ba460bfeb86aee5edb228e34527600e9360a4b2` | 142 |
| Mastodon | https://github.com/mastodon/mastodon | main | `b59ddc79241a9e72415d61334b3f748a916c789a` | `444741070266e06b65cef54b2a849cbf94ddb849` | 77 |
| Mbin | https://github.com/MbinOrg/mbin | main | `12247bc440f9a4f3b8180f945938ad3aba10f2f1` | `12247bc440f9a4f3b8180f945938ad3aba10f2f1` | 0 |
| Misskey | https://github.com/misskey-dev/misskey | develop | `64e5d21d69794117217f0cd9cca0710bfd4ede3b` | `b3ce198f4c55ace4daeba4cb1858b3a85bc9529b` | 27 |
| Mitra | https://codeberg.org/silverpill/mitra | main | `c2d3697c3fa0bf1ae41575504094ee340ce16c12` | `0b78782cd99f13bc5d447d353a16f357c0983741` | 8 |
| Mobilizon | https://framagit.org/kaihuri/mobilizon | main | `e4e3d70747e1214415540eceb2bafeefabf0695c` | `e4e3d70747e1214415540eceb2bafeefabf0695c` | 0 |
| Mutual-aid Shape Trees | https://github.com/reconnexion/mutual-aid.app | master | `a4559f8a1a2956537d436bb1f761cf1b5b6c747c` | `a4559f8a1a2956537d436bb1f761cf1b5b6c747c` | 0 |
| NeoDB | https://github.com/neodb-social/neodb | main | `87f75adb03ec4ab199174e5c7ddd3d866b8c9e42` | `3172ca9541c1b9b0c6d92538051b4d9733714b53` | 79 |
| NodeBB | https://github.com/NodeBB/NodeBB | master | `c5351fc7dc7dcc898ba5dba5cc8d2be382e11075` | `edc15e5eb03da0e6d44f47add1ae21e5e06e8ffb` | 39 |
| Official Nostr NIPs | https://github.com/nostr-protocol/nips | master | `24b2ae9fdfeb4e5c0d3be854df5977b81afe1983` | `c3fd9af17939316bf6d0d83a5759100f8b0a1bdb` | 4 |
| Owncast | https://github.com/owncast/owncast | develop | `a81259031403350495495bd85d21431c0f7c40e7` | `c2c11905c38ce89484530af3df0ffedcdfb40f8e` | 36 |
| PeerTube | https://github.com/Chocobozzz/PeerTube | develop | `9cf034c43a099abe48696725061c375b2f7fd06a` | `9cf034c43a099abe48696725061c375b2f7fd06a` | 0 |
| PieFed | https://codeberg.org/rimu/pyfedi | main | `dafa7fdba39bd90a3e6e59404f994b82dae54500` | `a21fd516c794aaa1a04d10e8a9d1caee71fc195f` | 20 |
| Pixelfed | https://github.com/pixelfed/pixelfed | dev | `adff127f4f70b6cb6140b0bef05bb5414313bf1c` | `dedfad5a9cee4403286183ab9f7828ff2a73648f` | 292 |
| Postmarks | https://github.com/ckolderup/postmarks | main | `3437b8ee99cccd5f508f444d454540272efb368d` | `3437b8ee99cccd5f508f444d454540272efb368d` | 0 |
| Sharkey | https://activitypub.software/TransFem-org/Sharkey | develop | `35a1c99d91864433a67bcf7baf25fbdcaccd46da` | `80bbc646b09e934ebc00ee4201dfbc3de4aadf38` | 104 |
| snac2 | https://codeberg.org/grunfink/snac2 | master | `296357c6849b69480e824608bcd1bb07f2d1e8dd` | `fb7961cdc05138e1344e80d16dc20c9a15b25f47` | 35 |
| WAFRN | https://codeberg.org/wafrn/wafrn | main | `a81c46c7ba387a289471c53abf9a6e026bf59fcc` | `40499aa81c10f7b77d815038b275bb9ea76b29e9` | 122 |
| Wanderer | https://github.com/open-wanderer/wanderer | main | `1c3446c1778067301a17c03059eb99b0f8a51cb4` | `1c3446c1778067301a17c03059eb99b0f8a51cb4` | 0 |
| WordPress ActivityPub | https://github.com/Automattic/wordpress-activitypub | trunk | `f032958278e2c942ef5056d5fcc7c4599b1d558d` | `2e7acfcde439df0b41729b09b09a583caa069a33` | 53 |
| WriteFreely | https://github.com/writefreely/writefreely | develop | `049aa2a25af41d20c400f2f9794b285f7b2958ec` | `049aa2a25af41d20c400f2f9794b285f7b2958ec` | 0 |
| XWiki ActivityPub | https://github.com/xwiki-contrib/application-activitypub | master | `4a56e79f0ec19f4b37beccdbf4218d66c84ec6c4` | `4a56e79f0ec19f4b37beccdbf4218d66c84ec6c4` | 0 |
| ZenPub | https://github.com/dyne/zenpub | flavour/zenpub | `52b22b120cdb8e60ad27c3f29188bbf144edd6f2` | `52b22b120cdb8e60ad27c3f29188bbf144edd6f2` | 0 |
| Fedify | https://github.com/fedify-dev/fedify | main | `e682b83f5a92627b3d99b3c525b5e7ea6a946785` | `621958bda6305b997cedc21c0e3821bdf7506769` | 27 |
| Ghost ActivityPub | https://github.com/TryGhost/ActivityPub | main | `47465e5d4d55fefaa9b821c3bea7611f1bf2dee7` | `4293b316b1514371068cba2852d35bde18da04ca` | 39 |
| Streams | https://codeberg.org/streams/streams | release | `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` | `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` | 0 |
| Takahe | https://github.com/jointakahe/takahe | main | `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` | `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` | 0 |
| Hollo | https://github.com/fedify-dev/hollo | main | `34faee429dfcf0e0b63fe41d146bf9c10aa3f297` | `31561242dd7f039d47740419615879137fb02217` | 27 |
| Loops | https://github.com/joinloops/loops-server | main | `b01ed9d9b8b49571c7cc50e4dce985dcb1869cb3` | `d92be6355f9431c75b4b67efa153f99d5d4946cb` | 30 |
| microblog.pub | https://git.sr.ht/~tsileo/microblog.pub | v2 | `9c8693ea555d6363c8e56798df640489fa6b4f44` | `9c8693ea555d6363c8e56798df640489fa6b4f44` | 0 |
| Vervis | https://codeberg.org/forgefed/vervis | main | `08ce4d8018a88d85618cde70a524dc5a2b3bb567` | `08ce4d8018a88d85618cde70a524dc5a2b3bb567` | 0 |
| Pleroma | https://git.pleroma.social/pleroma/pleroma | develop | `124f4ece1d2f0786e3774d750cdd84440e744517` | `b68f13b9597e35e17be5ffab4cd73881dde24f3f` | 24 |
| Iceshrimp.NET | https://iceshrimp.dev/iceshrimp/Iceshrimp.NET | dev | `28a407fa7890adef69af933854615e3a7b64bf26` | `ff69614237a2587079972e411540f7dc0b8309b5` | 18 |

<!-- end of UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-09-09.md -->
