# Upstream patch review - Batch BH

Date: 2026-10-23
Scope: GoToSocial current-head commit `311cecaeb6e302509c847d20e21185a7ec41d28d`.

## Upstream behavior

The patch adds punycode-normalized host comparison for account and status
dereferencing. It checks the initial and final account identifiers, account
URLs, status identifiers, `attributedTo` actors, and the final response URL as
a related-host set. It deliberately compares hostnames rather than full HTTP
origins.

Sources: [GoToSocial PR #5069](https://codeberg.org/superseriousbusiness/gotosocial/pulls/5069),
[mirrored commit patch](https://git.pleroma.social/pleroma/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d.patch).

## Native surface comparison

The BE's remote ActivityPub object fetch retains the final response URL and
checks final-response origin, fetched identifier, and response-object origin
before ingestion. `Pleroma.Object.Containment` also normalizes IDNA hostnames
and requires the requested object ID and selected actor identity to share a
strict HTTP origin. The core redirect-to-unrelated-object boundary is therefore
already guarded locally.

GoToSocial additionally checks every `attributedTo` entry and each account
`url`. Enforcing that aggregate rule wholesale would reject cross-domain
co-authorship and external profile URLs without evidence that those are invalid
ActivityPub references. That compatibility tradeoff is not justified by this
patch alone.

Disposition: core requested/final/canonical origin checks are already present;
aggregate host consistency across all attribution and presentation URLs is
deferred pending protocol-compatibility evidence. No source or changelog change
was warranted in this pass.

## Qualification

The exact commit patch was retrieved from the Codeberg-synced mirror and
compared with the canonical BE fetch and containment paths. No tests were run
because no code changed. This is one exact current-head disposition, not a
GoToSocial lane closure or a global matrix count.

<!-- end of Batch BH -->
