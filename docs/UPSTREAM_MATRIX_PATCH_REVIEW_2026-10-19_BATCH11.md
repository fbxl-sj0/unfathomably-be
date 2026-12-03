# Upstream Matrix Review, Forgejo Experimental Lane, 2026-10-19

## Scope and source limits

Reviewed Forgejo's official v17.0 release notes (released 2026-10-15), its
official May 2026 development report, and its federation FAQ. Codeberg's
Forgejo source pages were blocked by robots rules in this research path, so
this is a release/feature review, not a patch-by-patch source review. The
Forgejo lane remains open for source-level follow-up.

## Findings

- Forgejo's v17 release highlights repository funding metadata, issue and pull
  request reference autocomplete, LFS improvements, workflow APIs, and Actions
  job summaries. None of those release-note changes directly changes
  ActivityPub wire behavior.
- The issue/reference autocomplete is a useful local workflow pattern: offer
  issue or pull-request matches while a user types `#` or `!`. This may be
  relevant to Unfathomably's project-issue composer, but no FE source review
  was made in this batch and no UI change is claimed.
- Forgejo's official May report describes ActivityPub follow and feed support
  for federated notes, with interoperability limited at that point to Forgejo,
  Mastodon, and GoToSocial. The official FAQ still calls federation
  experimental and identifies moderation and access control as missing areas.
- Consequently, generic ActivityPub success must not be presented as proof of
  full Forgejo project/issue federation. Keep this target explicitly
  experimental, capability-gated, and tested for supported verbs and access
  boundaries before broadening the claim.
- No backend or frontend patch was justified by the released changes reviewed
  here. The exact Forgejo federation patches and current post-v17 development
  commits remain to be reviewed from an accessible primary source.

## Sources

- Forgejo v17.0 release notes: https://forgejo.org/2026-10-release-v17-0/
- Forgejo May 2026 report: https://forgejo.org/2026-05-monthly-report/
- Forgejo federation FAQ: https://forgejo.org/faq/
