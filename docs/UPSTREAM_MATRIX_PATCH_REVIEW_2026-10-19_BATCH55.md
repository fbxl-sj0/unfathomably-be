# Upstream matrix patch review, 2026-10-19, batch 55

This batch records a focused review of Bonfire's current main-branch commits. It
does not claim completion of the full matrix audit.

## Bonfire

- Official source: [`bonfire-networks/bonfire-app`](https://github.com/bonfire-networks/bonfire-app), main head `b76a51b8fbc8003eebb2ed0f68c057ad08ec0597` (2026-10-19 20:30 UTC).
- The official Atom feed exposed 20 latest commits dated 2026-10-16 through 2026-10-19. Patch path review found release/dependency updates, CI and flavour configuration, localization, and build-script changes. No other portable inbound/outbound federation behavior was identified in those 20 entries.
- Re-reviewed the behavior-bearing ActivityPub context change [`30ede37d5fae`](https://github.com/bonfire-networks/bonfire-app/commit/30ede37d5fae0db792ede9edb74af22e3d56c86): Bonfire maps `narrower` to `http://www.w3.org/2004/02/skos/core#narrower` with `@type: @id`, complementing its topic hierarchy vocabulary. The existing Unfathomably context had no SKOS mapping.
- Implemented the portable term mapping in `Pleroma.Web.ActivityPub.JSONLDContext` and added a focused regression assertion. The mapping makes the predicate available to JSON-LD documents but does not create group hierarchy data. Local groups still lack persisted parent/child relationships; no `narrower` values are emitted or inferred.
- The source cursor is refreshed to the observed head above. The feed exposes only its latest 20 entries, so this note does not claim that every Bonfire commit since the prior full source refresh has been enumerated. Source-head progress remains subject to the unresolved cross-batch reconciliation.

## Qualification and deployment

- Focused test added at `test/pleroma/web/activity_pub/jsonld_context_test.exs`; execution and formatter qualification remain pending.
- No frontend, runtime configuration, live node, or database was changed.

<!-- end of batch 55 -->
