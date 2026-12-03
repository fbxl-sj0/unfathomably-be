# Upstream matrix source refresh, 2026-10-20, batch 10

This batch records four non-GitHub repository heads queried from their
official APIs. These are source-head receipts, not a global matrix progress
numerator.

## Current heads

- Mobilizon, `kaihuri/mobilizon`, branch `main`:
  `f2590486f6ee056f01fa05412a16f9a08c65357e`, committed 2026-09-30. No newer
  commit was returned by the Framagit API.
- Gancio, `les/gancio`, default branch:
  `f5fab326ead2826a669f4a5b37a2f8ca5510a610`, committed 2026-10-19. The merge
  adds private string key/value event metadata for Gancio's plugin and API
  workflows. The exact patch requires owner/editor/admin access and explicitly
  keeps these values out of UI, export, and federation. This is local plugin
  state, not an ActivityPub event behavior, and Unfathomably has no equivalent
  plugin contract; no standalone local metadata table or API was added. This
  disposition closes this commit only; the wider Gancio lane remains open.
- snac2, `grunfink/snac2`, default branch:
  `0c4f33b24c41fe38a5fb8ace5f72faac36577590`, committed 2026-10-17. Five
  substantive commits immediately preceding the release-note head were
  reviewed below.
- Iceshrimp.NET, `iceshrimp/Iceshrimp.NET`, branch `dev`:
  `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`, merged 2026-10-17. Recent
  dependency commits and visible history were screened. Its commit-diff route
  redirects to sign-in during this source refresh. The gamma-aware thumbnail
  change (`4457e0a2bb929e51eaca9b2687659ccc19fc4875`) has since received a
  patch-level disposition and an equivalent implementation in the BE media-
  preview proxy: resize in linear RGB, then encode in sRGB. This closes that
  specific item only; the wider Iceshrimp.NET commit lane remains open.

## snac2 commit dispositions

- `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` recognizes a literal `RE:` URL
  only when the target object belongs to the author, then emits `quoteUri` and
  `quoteUrl`. Unfathomably already has structured quote IDs and automatically
  permits an author to quote their own object through `QuotePolicy`; importing
  snac2's body-text trigger would create a duplicate and weaker interface.
- `49c0e102337bf18c79c152ad20902586ab4005b9` corrects C `fseek` argument
  ordering. It has no Elixir/PostgreSQL analogue.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` replaces permissive `atoi` when
  decoding poll choices. The local Mastodon poll controller delegates to the
  shared vote validator; no equivalent unsafe coercion was found, so no code
  change was selected.
- `eada63b66f00a376424c2ff55918e028d5c870ec` removes expired token files with
  missing user IDs. The local cleanup already removes expired OAuth records,
  and OAuth tokens can be app-associated without a user. A broad null-user
  purge would risk deleting valid app tokens, so no matching repair was added.
- `8c0e4bc69c0481e838e0d8bf515445ff30fa6093` renames a cached RSS file so
  snac2's generic history route cannot expose it. The local user-feed route
  has no matching disk-history cache in the targeted code search; no local
  equivalent exposure was identified.

No runtime code changed in this batch. Tests were not run.
