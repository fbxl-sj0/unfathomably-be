# Upstream Matrix Patch Review: Friendica

Review date: 2026-10-20

## Source and reviewed head

Official source: `friendica/friendica`, branch `develop`.
The earlier bounded source screen ended at `ec809e9222fd`, dated 2026-08-16.
That historical screen covered ten entries, primarily new integration-test
coverage for request handling, notifications, photo deletion, and legacy
Twitter API routes. The current head was refreshed separately below.

## Image and accessibility patch

Reviewed Friendica PR #16047, merged 2026-08-16, titled "Multi-Image Layout &
Functional Alt-Text Buttons". It changes the native Friendica image grid to
pair attachments by row, adjusts masonry and mobile sizing, exposes image
descriptions as actual `alt` text, hides explicitly empty descriptions when
the accessibility option is enabled, and observes asynchronous composer
preview changes so photo controls can be repaired after the preview is
inserted.

The UI mechanics depend on Friendica's server-rendered templates, jQuery
composer, and CSS layout. Unfathomably uses a React `MediaGallery`, media-source
fallbacks, and separate video-frame preview handling. No matching failure was
established in this commit window, so the Friendica implementation is not
copied across frameworks. Its accessibility distinction between a missing
description and an intentionally empty one remains a useful design check for
future FE media work.

The added Friendica API tests do not introduce new federation behavior. The
commit does not justify changes to Unfathomably's Delete processing or media
storage.

## Direct-message conversation grouping

Reviewed Friendica core commit
[`73d0bcbe0acc96c2c407ca450a80d46520da859c`](https://github.com/friendica/friendica/commit/73d0bcbe0acc96c2c407ca450a80d46520da859c), which groups messages
by their shared `parent-uri`, returns the newest message as the Mastodon
Conversation status, and applies read/delete operations to the whole group.

Unfathomably's Mastodon view uses a stable local conversation-participation ID
and the latest direct activity for the shared ActivityPub context. That is the
equivalent local model, so no query or storage rewrite is warranted. Added a
focused regression test for a two-message direct thread, checking stable
conversation identity, latest-message selection, and the other participant's
account rendering. Qualification is pending; no runtime behavior change is
claimed from this review.

## Result

No BE or FE product patch was selected from the bounded August review or the
current-head refresh below. This does not claim that every Friendica commit or
every remaining matrix lane has been reviewed.

Primary sources:

- [Friendica previous reviewed head](https://github.com/friendica/friendica/commit/ec809e9222fd)
- [Friendica image and alt-text patch](https://github.com/friendica/friendica/pull/16047)

## Qualification result (2026-10-20)

The focused `conversation_view_test.exs` run was attempted through a temporary
no-space drive mapping. Mix reached the `:gun` dependency, but `erlang.mk`
could not launch `uname -s` or `uname -o` on this Windows host and stopped
before ExUnit ran. The regression is therefore unqualified, not failed. No
runtime BE code or live service was changed.

## Current-head refresh (2026-10-20)

The official `develop` head is
[`c0333d2a8776dd3287a0487723e15f0c9a12b687`](https://github.com/friendica/friendica/commit/c0333d2a8776dd3287a0487723e15f0c9a12b687),
dated 2026-10-19. Its ten-file patch moves addon clone and documentation URLs
from GitHub to Friendica's canonical `git.friendi.ca` host. The edits affect CI
workflows and installation/update guidance; they do not change federation or
conversation behavior, so there is no local runtime port.

The Mastodon DM-thread change in merge
[`73d0bcbe0acc96c2c407ca450a80d46520da859c`](https://github.com/friendica/friendica/commit/73d0bcbe0acc96c2c407ca450a80d46520da859c)
was already compared above and is not counted again. The Friendica lane was
already present in the current-head queue, so this refresh does not increase
the lane numerator.
