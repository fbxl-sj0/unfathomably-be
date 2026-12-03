# Matrix head review: NeoDB recommendation sources

- Repository: `neodb-social/neodb`
- Head reviewed: `7c834971285b2cd243ae68ef6ccda018e267289b`
- Commit: `Add recommendation API for dismissed items and a source filter`
- Patch scope: authenticated recommendation-source filtering, effective page-size calculation, and tests for source isolation, pre-limit filtering, unknown sources, and recommendation opt-out.

## Unfathomably disposition

No direct port selected. NeoDB adds `self` versus `following` to its personalized recommendation endpoint. Unfathomably's book catalogue endpoint browses bibliographic records, while its separate reading-discovery endpoint searches public reading objects already received locally. Adding a recommendation-source parameter to the catalogue would conflate book metadata discovery with reading-activity recommendations.

Potential product direction, not a commit backport: if we add personalized reading recommendations, make provenance explicit (the user's own activity versus people they follow), filter before applying the result limit, and preserve recommendation opt-out. That requires a product/API design and a meaningful ranking/source model; this commit alone does not supply one for our data.

No source, changelog, build, lint, test, or deployment change was made for this commit.
