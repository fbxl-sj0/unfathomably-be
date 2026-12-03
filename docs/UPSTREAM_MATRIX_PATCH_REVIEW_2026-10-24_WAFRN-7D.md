# Wafrn seven-day matrix review

## Scope and disposition

Reviewed all 71 commits by author timestamp in the exact 2026-10-16 18:36:04 UTC through 2026-10-23 18:36:04 UTC window from the official Codeberg repository. The matrix CSV was not edited.

### ATProto polls

Wafrn adds two different poll families, neither a built-in app.bsky.feed.poll primitive:

- TOKIMEKI uses creator-owned ATProto records under tech.tokimeki.poll.poll and tech.tokimeki.poll.vote. Poll records include options, an end time, a strong reference to the subject post, and creation time. Vote records reference the poll and identify an option index. Wafrn posts an external card at poll.tokimeki.tech and uses record backlinks to find votes.
- Blacksky Assembly uses community.blacksky.assembly conversation/statement/vote collections and the service DID for assembly.blacksky.community, plus its /api/v3 service. It is coupled to that external service and its service authorization.

The creator-owned TOKIMEKI model is a plausible future compatibility adapter, but it is a community lexicon, not a universal ATProto poll feature. A safe integration would need schema validation, bounded vote discovery, poll lifecycle and duplicate-vote rules, user-owned PDS writes, and a user-facing poll/results workflow. No isolated record writer or card embed would be sufficient, so no partial implementation was made.

### Transferable discovery pattern

Wafrn's Blacksky vote ingestion uses Constellation backlinks with a page cap, request timeout, record-fetch concurrency limit, delayed refresh, and cache. This is a useful pattern for discovering responses to a known ATProto object without consuming the full firehose. The BE search found no Constellation/backlink integration in the targeted ATProto paths (only an unrelated handle-backlink test). Treat targeted backlink discovery as a follow-up candidate for known local posts, with strict target scope and deduplication; this review does not enable broad firehose ingestion or claim that missing replies/reactions are fixed.

Other inspected changes in Bluesky account migration, mutes, polls, search, follow auto-accept, poll presentation, and navigation are product-specific. Their titles and touched paths were screened; no safe standalone BE/FE patch was selected.

No source or changelog changed, and no tests or deployment were performed. The complete reviewed commit inventory follows.

## Focused code paths reviewed

- 8bf07e132d4d and 883c9462c9ad: Blacksky Assembly poll implementation, Wafrn poll record adapters and ATProto thread/feed handling.
- 26e5a95d8031: local poll vote counts and poll presentation.
- ef55df833452: Bluesky identity migration and follow/post synchronization.
- abc573676951: mute behavior across routes, filters and UI.
- 835a6675f1d2: missing search posts in ActivityPub/ATProto feed handlers.
- 7dfa8f93aa26: auto-accept follow handling.
- 9db6c0088e1b: self-vote suppression.
- 21d4ec39f9a8 and 75691dbed1bb: themes and external-storage behavior.
- 28e762c45980 and bd828e8e347b: dashboard messages and follower-removal confirmation.

Evidence: Codeberg commit API and contents for wafrn/wafrn; targeted local BE search for Tokimeki/Blacksky poll collections and Constellation backlink handling. Relevant references: https://codeberg.org/wafrn/wafrn, https://atproto.com/specs/lexicon, https://poll.tokimeki.tech.
 
## Commit inventory

| Commit | UTC | Subject |
| --- | --- | --- |
| eb538e20402244b9335f6548369cb658d8beb9da | 2026-10-21T18:14:12+02:00 | Merge pull request '2026.10.02 - POLLS, Bluemoji, preparation for fulltextsearch, fixes the number 4' (#867) from preproduction into main Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/867 |
| bed77b1ab4e7fc9134735c50f892bbce584e5b83 | 2026-10-21T17:09:51+02:00 | Merge pull request 'Brazilian translation update and minor language fixed on EN' (#866) from brotosolar/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/866 |
| d1b826e6803e60c0278c4494517ee43c871fa647 | 2026-10-21T11:59:51-03:00 | Updates do brazilian translation |
| ebc87e9d9a1993c380636d6bb73220dd5e21df2c | 2026-10-21T11:59:37-03:00 | Small wording tweaks |
| 18a58328322e27cf4ff0d91690c9d6ea1060c211 | 2026-10-21T16:58:38+02:00 | Merge branch 'preproduction' of ssh://codeberg.org/wafrn/wafrn into preproduction |
| e2160693359196acbb2e1e20a841e6a004644977 | 2026-10-21T16:58:28+02:00 | Merge branch 'development' into preproduction |
| bba9b4d971d9fa44cc9d3d0709d8a93691119132 | 2026-10-21T16:57:37+02:00 | Merge pull request 'bluemoji. and log out button fix' (#858) from features/gabbo-branch into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/858 |
| 69d53f74b27a65af99fc37ebc6662e263ced0746 | 2026-10-21T16:57:10+02:00 | update after the base |
| d6a64fc0a7aecbf08aba01e45d6c1fbabc9fa013 | 2026-10-21T09:17:05+02:00 | poll ordering |
| 21d4ec39f9a82824251d505b875399bb85164bfb | 2026-10-21T00:01:46+02:00 | improve css themes on other users |
| 75691dbed1bbe5080595a613bbc81b995dffedce | 2026-10-20T23:40:25+02:00 | FIX s3 themes |
| c041fb65b6f1e717c01f1756f579d13dd5fc7afd | 2026-10-20T21:28:16+02:00 | Merge branch 'development' of ssh://codeberg.org/wafrn/wafrn into features/gabbo-branch |
| e858896fbb18727f0417a1b04295a203b2ab4016 | 2026-10-20T21:27:39+02:00 | RELEASE TIME |
| c18cff6f3bd603b925790936d53caf93cd3e28cc | 2026-10-20T21:26:53+02:00 | make privacy and other links to be able to be external |
| e4713fa5a535ed958b80b9add51fa0c050aea233 | 2026-10-20T20:39:25+02:00 | Merge pull request 'Update my wafrn handle to the proper format' (#862) from 13Character5/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/862 |
| 0adb71bc40a2fb97d8cd23d3aa755781059b069b | 2026-10-20T12:56:32-04:00 | fix gabboman's blueksky handle |
| f9136b5ae207c846fbf82b050975bfdd6240a829 | 2026-10-20T12:51:44-04:00 | Update my wafrn handle to the proper format |
| 18cb49710e3d04f129ddbf9f8a991083d61edcfe | 2026-10-20T17:29:52+02:00 | Merge pull request 'Reword the 'Enable Bluesky' warning page' (#860) from brotosolar/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/860 |
| cf828c2132ce6fc020a06f8c46e093ebc24d1499 | 2026-10-19T20:49:27-03:00 | Reword the 'Enable Bluesky' warning page |
| d9319ad0ff9c1636707e3b85c59b48afdcff55c3 | 2026-10-20T00:05:57+02:00 | Merge pull request 'Update my bluesky handle' (#859) from 13Character5/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/859 Reviewed-by: Alexia <cyrneko@noreply.codeberg.org> |
| ecf4757999a5f8f8b8de1869dd3eac9a4efb4565 | 2026-10-19T15:27:15-04:00 | Update my bluesky handle |
| 455c4797fa25eddb885bbfc4f3de37c61aa59a4f | 2026-10-19T18:04:14+02:00 | whoops |
| ef01eaa6813459c39ccbfba86733ef59c61d3f9d | 2026-10-19T17:31:30+02:00 | IM BLUE DABADIDABIDAAAAA |
| 5fcfaf333f41ecafb84896f7651b623cb2668189 | 2026-10-18T23:44:44+02:00 | HOTFIX performance |
| aede544d5e9bc61cd54e8446c7b96492e6993d7e | 2026-10-18T22:55:36+02:00 | Merge pull request 'Bluesky polls, granular mutes, and Bluesky linking fixes' (#855) from features/gabbo-branch into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/855 |
| 9c1a3cf198bac91fda4e8a2d5bee22c4e8a6bac7 | 2026-10-18T21:47:16+02:00 | get bluemoji working |
| ef55df833452fde324ad8e51fcfdba585afcfea1 | 2026-10-18T21:35:04+02:00 | improved bsky migration |
| abc573676951b637f2956468a9aaa4f371539508 | 2026-10-18T21:11:09+02:00 | improved mutes |
| 236c5b117762ecca38a2ac5a90d87ec682dcb63e | 2026-10-18T21:10:26+02:00 | Merge branch 'development' into features/gabbo-branch |
| 43f879d0cca4562546b03fa7a94699b8fbdfaec3 | 2026-10-18T21:09:42+02:00 | Merge pull request 'Gabboman handle fix, moar tag colors, and wafrn98 font' (#857) from 13Character5/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/857 |
| 22054580ce09f0eb95d77f6e63ac91e3e0a31c78 | 2026-10-18T13:59:39-04:00 | vv0ltz patch to wafrn98.css |
| 8c345e0345750b7f93bf2ad47085d9a1e25fad22 | 2026-10-18T13:41:33-04:00 | Gabboman handle fix, moar tag colors, and wafrn98 font |
| ac4110c98f79f921defcc251a7eb4f7cb4883081 | 2026-10-18T13:40:10+02:00 | readded create woot button |
| b6ceac77e5c2589c9a098c5caae58f6935acb0b5 | 2026-10-18T09:05:15+02:00 | Merge pull request 'Voidtoonballoon tag colors + other tag fixes' (#856) from 13Character5/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/856 |
| 3f7648be6d0de09f5a3a83a44cfb9bdec77d32c8 | 2026-10-18T00:18:06-04:00 | redinstead tag fix + new contributior |
| 4ac1f446a96c4e8d0235a02cdbb9c12425b63476 | 2026-10-17T17:34:08-04:00 | voidtoonballoon tag |
| 67f9d37ab26293749348e84ac9b67a3414ed5bd0 | 2026-10-17T17:33:24-04:00 | voidtoonballoon tag |
| 21658a3d042105b325c965430241d3860274562d | 2026-10-17T22:55:29+02:00 | fix ci |
| 835a6675f1d2c023c7591224b650370704a5ff9b | 2026-10-17T22:13:55+02:00 | fix bug with some posts not apearing on search |
| 8a3c11574dfebc810340d3d5df6472d490ff99c2 | 2026-10-17T22:11:44+02:00 | Merge branch 'development' into features/gabbo-branch |
| eeab7f96f03b31ddb1dd471b1494660e4ac030bf | 2026-10-17T21:46:47+02:00 | improved doc |
| 8bbde1b0939248eff2cfd6a75beaf8a9668c1a63 | 2026-10-17T21:45:40+02:00 | Merge pull request 'Added documentation for Cloudflare tunnelling.' (#845) from sunnydazed/wafrn:sunnydazed into features/gabbo-branch Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/845 Reviewed-by: Alexia <cyrneko@noreply.codeberg.org> |
| 41c7f446ce7d28ab23c278ad09dd085c1bc60caf | 2026-10-17T21:42:52+02:00 | UI Improvemnt |
| a5be241809813a94f5f4279bef6d54ec4eed6cea | 2026-10-17T21:42:32+02:00 | Merge pull request 'Neurodivergent tag colors' (#854) from 13Character5/wafrn:development into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/854 |
| 9db6c0088e1b3bc687e7d4b2a63dfca95368ef47 | 2026-10-17T21:40:08+02:00 | do not self vote |
| 063faba52317988d8613cdae02caee21fac6be4e | 2026-10-17T15:37:33-04:00 | more tag colors |
| aaebd7320896f3bae8e87f9954fcada54a46846b | 2026-10-17T15:17:33-04:00 | neurodivergent tag colors |
| c9b2e3053fbd06239aef1612b9993a625f127ce4 | 2026-10-17T21:11:36+02:00 | Merge branch 'development' of ssh://codeberg.org/wafrn/wafrn into features/gabbo-branch |
| 2b24402a5d7fb1a5949bc32254d5ae67131446d0 | 2026-10-17T21:11:22+02:00 | Merge pull request 'Various UI Changes' (#853) from okatotf/wafrn:rolimprov/variousuichanges into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/853 |
| 26e5a95d8031896f6190a9a12d9abcc4ccc5c01c | 2026-10-17T21:11:05+02:00 | display poll properly |
| 28e762c45980abc853b95faf647b0a4c7b0aa87a | 2026-10-17T14:34:36-04:00 | Add PMs to Dashboard list |
| 4dd5bc06af2b3b424d588d591b2f37be8fae1df8 | 2026-10-17T19:59:49+02:00 | Merge branch 'development' of ssh://codeberg.org/wafrn/wafrn into features/gabbo-branch |
| ec4f31d02b46926698c1ed4af664b95d10837769 | 2026-10-17T02:05:25-04:00 | Move woot to bottom |
| ebaba9e862918147fe1f4f099867e90f2bb0c7fb | 2026-10-16T23:39:25-04:00 | Add chevron |
| b7d4df6ae07d085a41c7975519cec19ae5ba4c38 | 2026-10-16T23:26:30-04:00 | Move Explore to Dashboard Header |
| 637a2c0c8c9c0f50f7c5b9ecb3d1d51f7f071f20 | 2026-10-17T13:07:19-04:00 | Compact Post Headers |
| bd828e8e347bf0c10176b8e461298bf57e775cec | 2026-10-16T21:11:16-04:00 | Add confirmation to follower removal |
| 4e35d97295772840bdaf877c91f16ade311c2148 | 2026-10-16T20:50:30-04:00 | Move Log Out to Settings |
| 472cc947c9abb2921abc0f61d333e63ea9feed9c | 2026-10-16T20:46:33-04:00 | Ungroup User Menu |
| 60be10d1f5450fd9545fc4d7ccfa1163f2774249 | 2026-10-16T20:42:00-04:00 | Ungroup Inbox |
| 883c9462c9ad1a0277251079c10d4efbae030f19 | 2026-10-17T19:16:58+02:00 | ok bsky polls test 2 |
| 0d1b7b9b03f397df6633351fcfbc0e20c9df58ed | 2026-10-17T15:28:44+02:00 | Merge pull request 'make buttons and some other things nicer' (#851) from cyrneko/nicer-buttons into development Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/851 |
| 24fea698b69874bd5e4cd9604f6aa0f65fbbb122 | 2026-10-17T15:25:32+02:00 | various small fixes |
| fd831dfd7064ba7bbf67770ab9a43499fa59f7bc | 2026-10-17T13:58:12+02:00 | Merge branch 'development' of ssh://codeberg.org/wafrn/wafrn into features/gabbo-branch |
| 69d8246f4532a5c8d086f993e60c9fc3bae6da9c | 2026-10-17T13:57:42+02:00 | Merge branch 'main' of ssh://codeberg.org/wafrn/wafrn into features/gabbo-branch |
| 8bf07e132d4d3ceaf0dea4d402f831dc739155cc | 2026-10-17T13:45:21+02:00 | POLLS |
| 0e1d009ac19ffc6a3d81560d7c8567eeb1f86847 | 2026-10-17T10:09:58+02:00 | Merge pull request '"Expand woot" wafrn98.css fix' (#850) from vv0ltz/wafrn:main into main Reviewed-on: https://codeberg.org/wafrn/wafrn/pulls/850 |
| 33af974d0d1f4230b6733d4347d058227fd8aef1 | 2026-10-17T03:38:40+02:00 | "Expand woot" wafrn98.css fix Makes it silver with proper box-shadows instead of navy blue |
| 7dfa8f93aa26e9af257403dc2a6f0cd27c2a7a20 | 2026-10-17T01:01:56+02:00 | fix autoaccept not working |
| ed63115e38719f11c8e6e853e8395cdaeec34126 | 2026-10-17T00:20:31+02:00 | pinned faster |
| 83222921a0c3eaa3a8f22a86f6f3f957c7ce3140 | 2026-10-16T23:24:48+02:00 | blacksky polls |

## Targeted backlink implementation reconciliation

The earlier disposition saying no local backlink integration was stale. Current canonical BE already has `Pleroma.Workers.ATProtoReplyBacklinkSyncWorker` and `Pleroma.ATProto.Backlinks`: for a mapped local public post, it queries the bounded `app.bsky.feed.post:reply.parent.uri` backlink index, limits candidate records and imported replies, deduplicates the worker, and hydrates each candidate only after the bridge verifies the exact parent. This is the same targeted, no-firehose discovery principle identified in Wafrn's Blacksky vote ingestion, already applied locally to replies. The Wafrn poll lexicons remain service-specific and are not a universal ATProto poll contract. No duplicate source patch is warranted.

A targeted search of the test tree found no worker-level coverage for `ATProtoReplyBacklinkSyncWorker`; the pure backlink helper has its own test module, but the worker's visibility, parent-verification and scheduling boundary should receive an integration test when a supported BE test runner is available. The focused BE test attempt in this session could not reach ExUnit because Windows `erlang.mk` requires `uname`; WSL is not installed. No tests for this worker or deployment are claimed.

Follow-up: added `test/pleroma/workers/atproto_reply_backlink_sync_worker_test.exs` to prove that followers-only posts and records without a current local ATProto link are cancelled before any backlink-index request. The tests are not run or qualified in this environment; the original runner limitation remains.
