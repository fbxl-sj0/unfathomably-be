<!--
Project: Unfathomably peer comparison
File: UPSTREAM_MATRIX_PODCAST_MATERIALIZATION_2026-10-05.md
Purpose: Record the native RSS metadata gap identified by the NeoDB review.
Responsibilities: Peer evidence, native data ownership and qualification scope.
Does not claim release-wide qualification, live deployment or catalogue import.
-->

# Podcast materialization comparison

NeoDB commit `1ef3b31c111265d0f85f028e398acee539f17d2c` reads the
podcast parser's `total_time` as positive, bounded integer seconds instead of a
missing duration field. See the [fixed source](https://github.com/neodb-social/neodb/blob/1ef3b31c111265d0f85f028e398acee539f17d2c/neodb/catalog/sites/rss.py).

Unfathomably does not use that parser. Its RSS/Atom materializer dropped audio
enclosures and duration entirely, retaining only article text and images. The
frontend duration normalization completed in native-059 could not recover
metadata that never reached storage.

The native repair extracts declared audio enclosures, preserves their exact
validated URLs, and accepts positive seconds or RSS clock forms. ActivityStreams
objects use `Audio` with an audio attachment and xsd:duration timing. Artwork
continues through the existing image path. Unknown timing remains absent, not
zero, and ordinary non-audio articles are unchanged.

Feed fetching, redirect checks, XML entity restrictions and media-proxy SSRF
checks remain with their existing owners. No media download is added to polling.
The refresh allowlist includes type and timing so earlier articles can acquire
playable metadata without another Create or notification. No production test
content is used.

Scoped qualification must prove real RSS/Atom parsing, native database storage,
media rendering, refresh identity, malformed timing and URL controls. Frontend
release qualification, every-page soak and HA rollout remain separate gates.

<!-- end of UPSTREAM_MATRIX_PODCAST_MATERIALIZATION_2026-10-05.md -->
