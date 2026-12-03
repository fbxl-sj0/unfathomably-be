# Upstream matrix patch review continuation, 2026-10-23

This receipt tracks the current-patch review separately from the historical
legacy ledger. It is a checkpoint, not a claim that the full matrix audit is
complete.

## Scope and progress

- Frozen matrix inventory: 53 refs across 52 projects.
- 12 matrix refs now have an explicit latest-patch disposition in this pass;
  41 still need patch-level review.
- Four moved-head patches (Discourse, Lemmy, Misskey, and Fedify) were reviewed
  in a separate head-recheck pass. They are not counted again here until their
  exact reference mapping is reconciled.
- One head remains unverified: microblog.pub SourceHut `v2`. The public mirror
  is stale and the official source host did not provide a usable unauthenticated
  response.
- The legacy ledger remains a distinct workstream. Its Gancio row 288 proof is
  recorded separately; it does not advance this patch-review count.

## Patch dispositions

| Matrix ref | Commit | Finding | Disposition |
| --- | --- | --- | --- |
| ActivityPods | `447325b127c7325b0be1d0a9dbc2783ca0c436e9` | Compress profile photos before upload. | Already covered by FE image-field resizing and the shared 200 KiB image budget. No duplicate implementation. |
| Bonfire | `f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc` | Automated changelog aggregation only. | No product behavior to port. |
| Bonfire UI Social | `bd8947c729de2cd1bae6176a07ddb7f566b7da6f` | Adds staged feed filters for people, tags, domains, object types, and media types. | The FE already uses a draft plus explicit Apply/Clear flow for tag/media filters. Additional facets need matching BE query semantics first; no UI-only controls added. |
| BookWyrm | `45c86b12d3475e1a0a52ccd25d40b1973a41f367` | Locale and whitespace maintenance. | No portable runtime behavior change. |
| Castling.club | `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` | Adds a one-week npm minimum release age. | Equivalent Yarn 4 setting, `npmMinimalAgeGate: "1w"`, is already present in FE `.yarnrc.yml`. |
| Discourse ActivityPub | `d89d1b0131bbce4dc4102b1409f797be39b41961` | Translation YAML updates only. | No source behavior to port. |
| dokieli | `4c1ff6eadc821bee56d3522d90816f55eefb8104` | Browser-extension worker fetches archive snapshots without leaking Solid authorization. | Extension-specific transport boundary; Unfathomably has no analogous extension worker. No direct port selected. |
| Flohmarkt | `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` | Removes a template guard around the tag cloud when editing an item. | Flohmarkt-template-specific; no equivalent local failure established. |
| Friendica | `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` | Checks cached ActivityPub contacts before routing a remote URL to item-follow logic. | Local remote-follow flow distinguishes status objects from accounts and has coverage for both paths. No behavior defect demonstrated; retain actor-vs-object separation as a regression concern. |
| Wanderer | `decc55787ba063216bc5068bc1c525c8c0dfd826` | Release sync includes bounded repair of missing or stale search documents, rich-text sanitization, private-trail comment suppression, object ownership checks, and attachment-shape tolerance. | The search-repair lesson exposed a local gap: our existing job removed obsolete indexed documents but never discovered SQL objects absent from Meilisearch. A bounded, cursor-based repair worker is included in this continuation. The other Wanderer behaviors need separate code-path comparisons before any port. |
| Manyfold | `93e78f89667cd9dcd69ba58f958b71e0f69679fe` | Relaxes and refreshes the AWS S3 SDK dependency bound. | Ruby dependency maintenance, not applicable to the Elixir/TypeScript stack. |
| WordPress ActivityPub | `7dc8a6d66f83b599f9e37922071c914a6c735509` | Reaction buttons explicitly inherit theme font and line-height. | FE reset already applies inherited native-control typography; no duplicate CSS required. |
| Ghost | `268846abf3d3b65d33fc61d84200accc6d21382f` | Restores the whole CommonJS `require.cache` after tests that load dependent modules. | Test-harness-specific CommonJS behavior; no equivalent cache mutation pattern identified in the reviewed Elixir/FE paths. |

## Block-synchronization migration reconciliation

The block-synchronization migration is adopted into the current-patch workstream,
not the legacy ledger. Canonical BE already contains
`priv/repo/migrations/20261017213000_create_block_synchronization_states.exs`,
the `State` schema and revision journal, the bounded retention worker, focused
state/reconciler/worker tests, and the migration ordering contract in
`BLOCK_SYNCHRONIZATION_IMPLEMENTATION.md`.

The migration creates only the revision-marker table and indexes; it does not
backfill blocks or enable synchronization/disclosure. Do not create a duplicate
migration. Production migration execution remains a separately coordinated
rollout action; this review did not touch guardians, supervisors, or live
migration controls.

## Next work

Continue patch-level review from the frozen matrix inventory, not from the
legacy ledger. Resolve the SourceHut `v2` head when official access permits.
This continuation adds the search repair worker and its additive checkpoint-name
migration; it has not been qualified or deployed. Do not touch protected
guardian, supervisor, or live migration controls.
