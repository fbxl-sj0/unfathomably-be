# Upstream Matrix Source Refresh - 2026-10-19, Batch 3

## Scope and accounting

This batch refreshed current-head metadata for 19 resolved source-census entries
using their repository APIs. It reviewed three relevant patches. A head check is
not a patch-level audit, and the refreshed-head count is not advanced until this
batch is deduplicated against the prior 25 confirmed lanes. The 2026-10-01
coverage CSV remains a historical snapshot and is not rewritten here.

At least three entries in this batch overlap known prior refreshes: Forgejo,
Pixelfed, and NodeBB. The unique current-head total is therefore between 25 and
41 of 52 resolved source heads, with at least 11 still to refresh. FediGroups
remains the separate hosted behavior lane with unverified source mapping.

## Current source heads

| Project | Branch | Head | Latest subject |
| --- | --- | --- | --- |
| dokieli | main | [66083423702f](https://github.com/linkeddata/dokieli/commit/66083423702f0b0c05f3eb9d96bf7b061e7d11aa) | Register annotation stores per visibility and keep an annotation index |
| Friendica | develop | [ec809e9222fd](https://github.com/friendica/friendica/commit/ec809e9222fd0420b99a86e0f90a6285efa48de1) | Merge request-handler test coverage |
| Friendica addons | develop | [ca420749a8df](https://github.com/friendica/friendica-addons/commit/ca420749a8df9cb47182476bc3d71578886886b6) | Add OpenID Connect addon |
| Funkwhale | develop | [5a324385ba00](https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/5a324385ba0007e262ee982b742004908f68d4b0) | Persian translation |
| Iceshrimp JS | dev | [feee759dc4e8](https://iceshrimp.dev/iceshrimp/iceshrimp/commit/feee759dc4e8b54c96917a82da654589f490c5cb) | Always enforce secureMode |
| Lemmy | main | [fc640cf86a13](https://github.com/LemmyNet/lemmy/commit/fc640cf86a130bc897d83dbd06d84c3c7d9b16e3) | Update Extism and Rust versions |
| Mutual-aid Shape Trees | master | [4071d5de07a7](https://github.com/reconnexion/mutual-aid.app/commit/4071d5de07a7919fe61b39eea823df98f9793ee7) | Compress images before upload |
| NodeBB | master | [ba45dd7e4f46](https://github.com/NodeBB/NodeBB/commit/ba45dd7e4f46ecc0ebe531df1042247f599ba871) | Update database search dependency |
| Official Nostr NIPs | master | [37db639582d8](https://github.com/nostr-protocol/nips/commit/37db639582d857e12468dcccd99b2c7f1d657da9) | Clarify empty NIP-01 filter lists match nothing |
| Owncast | develop | [68fac96cf70c](https://github.com/owncast/owncast/commit/68fac96cf70cbb45d472de1e242e3fb063c657da) | Security dependency update for kin-openapi |
| PieFed | main | [7ea23e4f5670](https://codeberg.org/rimu/pyfedi/commit/7ea23e4f5670f1b842c11482d46464fdb7f43664) | Environment-variable examples |
| Pixelfed | dev | [080b81e97e04](https://github.com/pixelfed/pixelfed/commit/080b81e97e04913a0f8616603d0da382dcf03d4d) | Merge staging |
| Postmarks | main | [3437b8ee99cc](https://github.com/ckolderup/postmarks/commit/3437b8ee99cccd5f508f444d454540272efb368d) | Lint fixes |
| Sharkey | develop | [752a392d3b0f](https://activitypub.software/TransFem-org/Sharkey/-/commit/752a392d3b0fc1d98d1909864e1520f5ac0935af) | Node.js version updates |
| WriteFreely | develop | [5d1bc057e86a](https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7) | Merge commit |
| ZenPub | flavour/zenpub | [52b22b120cdb](https://github.com/dyne/zenpub/commit/52b22b120cdb8e60ad27c3f29188bbf144edd6f2) | Elixir upgrade |
| Takahē | main | [d45f22c9c2f5](https://github.com/jointakahe/takahe/commit/d45f22c9c2f5e4feec9f9692c36b8385d51ec981) | Python environment changes |
| Hollo | main | [e1523e6f9971](https://github.com/fedify-dev/hollo/commit/e1523e6f9971b35dbff27017fb4d8a2bfc9b1081) | Merge srvx HTTP-server work |
| Forgejo | forgejo | [cf64767a1e4a](https://codeberg.org/forgejo/forgejo/commit/cf64767a1e4a9e209f9e885d55a2254ec3b7d481) | Swagger UI dependency update |

## Selected patch dispositions

- **Pixelfed:** commit [`b41a311ffad6`](https://github.com/pixelfed/pixelfed/commit/b41a311ffad64adb414d2ace3d81d338c914bbac) fixes Redis sorted-set timeline scores when a status ID is not a timestamp, versions the affected cache keys, and corrects the pagination cursor. The local timeline endpoints query ActivityPub data through PostgreSQL rather than Pixelfed's Redis sorted-set cache, so this patch does not identify a matching local defect and was not copied.
- **Lemmy:** commit [`75c14a94fe4a`](https://github.com/LemmyNet/lemmy/commit/75c14a94fe4aaad58d534491ab488b983b49f48b) marks personalized front, notification, and moderator RSS feeds private to prevent intermediary caching. The local RSS controllers expose public or unlisted status data only; the user feed calls `fetch_public_or_unlisted_activities/1`, and the tag feed uses public activity queries. There is no corresponding authenticated private RSS response in these controllers, so no cache-header change was selected.
- **Mutual-aid Shape Trees:** commit [`3e1a0bc8a271`](https://github.com/reconnexion/mutual-aid.app/commit/3e1a0bc8a27177e314ce34f31e24aac30b23a2db) moves ad-comment mail notifications to the creator's Pod and supplies an ad deep link. Its Pod email-notification contract is different from the local status/notification stream. Reusing the ActivityStreams `url` link for a local comment may also change where clients open that comment, so no wire change was selected without a separate UI and protocol audit.
- **Iceshrimp JS:** the head title indicates a secure-mode enforcement change, but the repository's commit page and commit-detail API require sign-in in this environment. The patch body was not available; no security conclusion or code change is claimed.

The remaining head rows above are metadata refreshes only. In particular, release,
translation, dependency, and toolchain subjects were not counted as federation
patch reviews.

## Corrected live source coordinates

The historical coverage CSV contains several GitHub coordinates that now return
404 or are not the project's canonical source. Use these current locations for
future source refreshes:

- Funkwhale: `https://dev.funkwhale.audio/funkwhale/funkwhale`.
- Iceshrimp JS: `https://iceshrimp.dev/iceshrimp/iceshrimp`.
- PieFed: `https://codeberg.org/rimu/pyfedi`.
- Forgejo: `https://codeberg.org/forgejo/forgejo`.
- Sharkey: `https://activitypub.software/TransFem-org/Sharkey`.

Do not interpret an obsolete GitHub URL returning 404 as a source with no current
commits. Preserve the 2026-10-01 CSV as historical evidence and consult this
correction note for live head checks.
