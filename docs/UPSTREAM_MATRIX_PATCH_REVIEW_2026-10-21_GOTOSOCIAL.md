# Upstream matrix patch review: GoToSocial

Review date: 2026-10-21

The current GoToSocial source mirror returned commit
`311cecaeb6e302509c847d20e21185a7ec41d28d` dated 2026-10-21. This corrects
the earlier failed lookup: the commit is valid, but the GitHub API was the
wrong endpoint for this Codeberg-hosted project. The change is reviewed in its
full patch, not inferred from the short commit title.

## High-priority security candidate

`311cecaeb6e302509c847d20e21185a7ec41d28d`, “Ensure relevant URIs all on
same host when dereffing statuses + accounts”:

- Account dereferencing snapshots the initially requested URI before any
  enrichment. Once the actor is parsed, it first retains the existing
  canonical-URI match check, then compares the account ID, all account URLs,
  the fetched URI, and the initial URI for same-host agreement.
- Status dereferencing compares the final URI, `attributedTo`, the status ID,
  and all status URLs. The later actor/status relationship check also uses the
  same normalized-host helper.
- Host comparison punycodes each parsed host before comparison, so Unicode and
  ASCII IDN spellings do not produce a false mismatch. Mismatches and malformed
  host values are classified as malformed remote data.

This is a strong candidate for Unfathomably's remote actor/object dereference
boundary. It closes a class of confused-origin cases where an otherwise
well-formed remote response mixes its fetched origin, canonical ID, actor, or
human URLs. Do not reduce this to a comparison of only `actor` and object ID;
the initial fetch URI and every advertised URL are part of the upstream
invariant. Local source mapping and adversarial regression coverage remain
required before porting.

## Other recent changes reviewed

- `d02dc1533a89aa71aed9235ececfc6676795693f` catches JSON parse failures in
  the admin ActivityPub URL debugger and leaves non-JSON response bodies
  readable. This is useful operational polish but is specific to GoToSocial's
  debug UI; port only if our corresponding tool currently turns remote HTML or
  malformed JSON into a browser error.
- `0be6d0eb85fae22c2d8f1e078849c02fe0fa0e47` uses `net.JoinHostPort` when
  constructing the Let's Encrypt listener address, fixing bracket formatting
  for IPv6 literals. This is a general networking lesson; compare against our
  listener/config code before changing it.
- `ca33d8f86c94fc1a9211be2527af7876c07b2f73` only bumps Go/build/Alpine
  versions. It is not a behavior port candidate.
- `fad24a7789c516eb4831c7465eb03839f8d94e3a` adds a log line for an
  emptying-mentions migration. Review the migration context and our own
  migration observability before adopting similar logging.

## Disposition

- No local BE or FE source was changed in this review. The same-host validation
  remains the next security source-mapping task; this document is not evidence
  that Unfathomably lacks the guard or that the candidate has been implemented.
- No builds, lint, tests, or deployment were run.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_GOTOSOCIAL.md -->
