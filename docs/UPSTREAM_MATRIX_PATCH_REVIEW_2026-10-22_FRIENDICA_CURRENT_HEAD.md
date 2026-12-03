# Friendica current-head patch review

Date: 2026-10-22
Project: Friendica `develop`
Reviewed head: `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`
Scope: the eight latest commit nodes at the current branch head, including the merged changes through 2026-10-22.

## Findings and dispositions

- PeerTube remote-item discovery (`bb2d5a74f489854436c76abefb8dc7dd9b452159`, merged by `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`): Friendica tries its remote-item resolver when a supplied URL is neither a known contact nor an ActivityPub contact. Unfathomably already routes uncached item URLs through `Pleroma.Web.ActivityPub.NativeObjectResolver`; `/api/v1/pleroma/remote_follow` redirects a resolved status to its local post page. The controller regression case uses a PeerTube video URL and checks this resolution handoff (`test/pleroma/web/twitter_api/remote_follow_controller_test.exs`, test "resolves an uncached native item URL to its visible post"). The native-object resolver route also returns resolved ActivityPub statuses for the Worlds UI. No source change warranted.
- GD decode memory guard (`c4ba51954cc57c3c8f0b38f037f5ffb0d7e27912`, with test update `5e29937cab608b56771d5950094caa746b46062c`, merged by `faf0ce587f0d8a289efd84b6ab997d956ccd0ea9`): Friendica reserves memory for both GD's decoded 4-byte-per-pixel bitmap and a second bitmap used by rotation/scaling. This exact accounting is PHP-GD-specific. Unfathomably routes configured Mogrify transformations through its media-transform helper and uses `ffprobe` for metadata extraction; copying the GD formula would not enforce a meaningful budget in those external processes. No threshold was copied.
- Release-candidate synchronization (`2ed258904082cfc63f32f927e8160ef9e69185d3`): this adds Friendica's Woodpecker workflow and merge script for syncing RC branches into `develop` while preserving selected version files. It is project release-process plumbing, not a runtime behavior or safe direct backport.
- Group timeline keyset paging (`239565c3e5cfe5e1b7500128f5860c2477e106de`, merged by `9b9bac5e3e52dbd309d02c9b594fd670aca62f2d`): Friendica's query unions two different tables for a contact group, then groups duplicate roots; it preserves a separate paging ID so the cursor advances by the underlying post/reply row. Unfathomably's Mastodon list endpoint uses a bounded activity query, while its federated-group endpoint queries group-addressed activities directly and applies its own Nostr chronology rule. There is no equivalent union cursor to repair, so no patch warranted.
- Contact-icon contrast (`f0a422bbf4e17d2d8e7c940e928914178e9a83ef`, merged by `043527f06f2d4644135e6682e48ca1361ab8ce2b`): this changes opacity in Friendica's `frio` theme only; there is no matching shared component in Unfathomably FE to which the numeric CSS adjustment should be copied.

## Result

The current Friendica head was reviewed against the canonical Unfathomably BE and FE. One especially relevant upstream behavior, resolving a PeerTube post URL when it is mistaken for an account-follow URL, is already implemented and covered by a targeted regression case. The other reviewed changes are runtime-specific or structurally different. No BE or FE source patch was justified by this head review.

## Upstream references

- https://github.com/friendica/friendica/commit/7f4568c91c65fc0ac0df75a75fc9e6696c9e3604
- https://github.com/friendica/friendica/commit/bb2d5a74f489854436c76abefb8dc7dd9b452159
- https://github.com/friendica/friendica/commit/faf0ce587f0d8a289efd84b6ab997d956ccd0ea9
- https://github.com/friendica/friendica/commit/c4ba51954cc57c3c8f0b38f037f5ffb0d7e27912
- https://github.com/friendica/friendica/commit/5e29937cab608b56771d5950094caa746b46062c
- https://github.com/friendica/friendica/commit/2ed258904082cfc63f32f927e8160ef9e69185d3
- https://github.com/friendica/friendica/commit/9b9bac5e3e52dbd309d02c9b594fd670aca62f2d
- https://github.com/friendica/friendica/commit/043527f06f2d4644135e6682e48ca1361ab8ce2b