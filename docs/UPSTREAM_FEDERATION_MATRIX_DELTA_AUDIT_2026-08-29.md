<!--
  Unfathomably backend
  File: docs/UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-08-29.md
  Purpose: Record the complete federation-matrix delta audit after 2026-08-12.
  This file does not claim source compatibility with the reviewed projects.
-->

# Federation matrix delta audit ending 2026-08-29

## Method and scope

The previous matrix audit recorded the reviewed head of each source unit on
2026-08-12. This audit refreshed those repositories without resetting their
working copies, compared every reachable commit after each recorded head, and
used a time-bounded ancestor for Owncast after its public branch history was
rewritten. Hollo, Loops, microblog.pub, Vervis, and upstream Pleroma were added
because they entered the active compatibility matrix after the earlier audit.

The resulting corpus contains 2,969 commits across 52 source units. Every
commit was indexed by project, identifier, date, subject, and changed path.
Protocol, security, delivery, media, discovery, data-shape, dependency, and
user-workflow candidates then received patch-level comparison against the
current BE and FE. The accompanying
`UPSTREAM_FEDERATION_MATRIX_DELTA_2026-08-29.tsv` records every project cursor,
reviewed head, and commit count without workstation-specific checkout paths.

## Implemented lessons

- Pleroma `6a5ca6213a` added periodic Oban reindexing. Unfathomably uses the
  current Oban 2.24 service API rather than Pleroma's deprecated plugin alias,
  running it weekly to control job-index bloat.
- Owncast `ea11746363` restricted browser-push destinations. A fixed provider
  allowlist would reject valid standards-based push services, so Unfathomably
  instead requires public HTTPS at subscription time and repeats DNS, address,
  and redirect validation at delivery time.
- NeoDB `aa425b414d` converted malformed inbox input into client errors. The
  same review exposed an unsigned relayed-Create clause that directly indexed
  a missing object map; malformed and private targets now fail closed with 400.
- Hollo `9412e843e0` implemented FEP-c0e0 reaction collections. Local Note,
  Question, and Article objects now advertise a bounded, visibility-aware
  `emojiReactions` collection made from the reactions already stored locally.
- Current FE package metadata was compared with registry releases. Compatible
  packages were refreshed, while TypeScript remains on 6.x because the current
  typescript-eslint 8.68 peer contract explicitly excludes TypeScript 7.

## Confirmed existing or stronger behavior

- NodeBB `2d0e90b8e8` and Owncast `655add79bb` bind signed requests to the raw
  body digest. Unfathomably computes Digest and Content-Digest assignments in
  the Plug body reader before JSON parsing and rejects body-bearing signatures
  that do not cover either digest.
- Discourse ActivityPub `bfa925d4b0` accepts a Group signer for a wrapped group
  activity. `GroupActivityVerifier` already authenticates the wrapper origin,
  accepts same-origin embedded work, and refetches cross-origin activities from
  their canonical identifier before normal validators run.
- Pixelfed `3d82a8e8b2` and WriteFreely `3e56d3ab17` and `36dd733586` close
  remote-media, inbox, and WebFinger SSRF paths. Federation and rich-media HTTP
  pools already force the shared public-address middleware, validate every A
  and AAAA answer, pin the selected address, preserve Host, and revalidate each
  redirect.
- Mastodon `28d02eb873` handles actors with null public keys. Public-key lookup
  already has binary guards and returns an empty candidate list for malformed
  or absent keys.
- PeerTube `1b99282aed` bounds remote thread traversal. Remote replies already
  have independent page, item, depth, cycle, host-retry, and rate-limit bounds.
- Funkwhale `484c765b75` serializes playable Audio attachments separately from
  their browser page. The outgoing Audio compatibility branch already restores
  the Funkwhale context and top-level playable Link after ordinary attachment
  validation.
- Gancio collection pagination changes are covered by the shared
  `RemoteCollection` reader, which accepts roots and pages, follows same-origin
  first/current/next references, stops cycles, and enforces page and item
  budgets.
- WriteFreely private-blog exposure does not translate into a local gap:
  unauthenticated actor outboxes use the existing visibility query and exclude
  followers-only, direct, list, and local-only objects.

## Security and dependency disposition

`mix hex.outdated --all` reported every Hex dependency current, and
`mix hex.audit` reported no retired package. The frontend registry comparison
found only compatible release drift and `yarn npm audit --all --recursive`
reported no advisory. Yarn constraints and highest-version deduplication were
also clean before the refresh.

Gun and Cowlib remain vendored because their local sources contain security
fixes newer than version-based advisory scanners understand. Dedicated tests
exercise request-header, structured-header, cookie, and Link-header injection
boundaries. The remaining path dependencies are small project-specific
parsers or data helpers; the pinned eblurhash Git revision and every path/Git
manifest were included in the manual inventory rather than being silently
treated as Hex packages.

## Non-transferable changes

Most remaining candidates were storage migrations, framework upgrades, local
moderation policy, deployment packaging, product-specific UI, or fixes for
code paths Unfathomably does not contain. They were not copied merely to inflate
the patch count. Remote `emojiReactions` backfill also remains deliberately
separate from local collection publication: importing historical reactions
must not emit fresh notifications or allow a remote collection to amplify
actor fetches, so it requires a no-notification background ingestion contract
rather than reuse of the live inbox pipeline.

<!-- end of docs/UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-08-29.md -->
