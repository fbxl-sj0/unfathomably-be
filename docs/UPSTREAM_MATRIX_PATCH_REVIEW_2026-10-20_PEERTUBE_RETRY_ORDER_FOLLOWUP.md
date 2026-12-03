# PeerTube channel-import retry ordering follow-up - 2026-10-20

## Reviewed upstream commits

- `327f6697305026cd7afacb3e50075f2074fa46f8` keeps a channel-import marker
  in retry payloads and preserves the imported video's source publication time
  when a failed import is eventually published. Its regression test forces
  the first channel item to fail, retries it later, and checks that channel
  order still matches the source playlist.
- `4b6777c83d8e147c5474e7fce4fe19b1d1fe29c8` makes PeerTube's video
  redundancy download timeout configurable and uses it for both active mirror
  downloads and orphan cleanup.

## Unfathomably disposition

The channel retry ordering behavior is already supported at the ActivityPub
consumer boundary. `Pleroma.Web.ActivityPub.VideoObjectDiscovery` selects
`originallyPublishedAt` before `published` and `uploadDate`; a PeerTube source
that preserves its original publication time therefore exposes the ordering
timestamp Unfathomably expects for its native video presentation. No channel
import retry marker or second timestamp is needed in the consumer, and no
source change is justified by this commit.

The redundancy timeout has no local mirror-download analogue. Unfathomably
resolves and presents remote PeerTube videos but does not operate as a
PeerTube video redundancy downloader, so copying the timeout option would add
dead configuration rather than harden a live transfer path.

These are two commit-level dispositions, not completion of the PeerTube
source lane or the seven-day PeerTube history. The seven-day substantive slice
remains 19/19 dispositioned according to its separate review receipt; this
follow-up does not change that count. No tests, lint, build, or deployment were
performed.
