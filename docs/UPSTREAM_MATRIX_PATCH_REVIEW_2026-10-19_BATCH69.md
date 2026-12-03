# Upstream matrix patch review, batch 69

Date: 2026-10-19

This batch reviews recent upstream changes against the current Unfathomably BE
and FE behavior. A peer change is not copied merely because its subject sounds
generally useful; it must address a behavior that exists in our product.

## Reviewed changes

### BookWyrm

- `bookwyrm-social/bookwyrm` main reached `167fbe0c5814dbfd64ebba8c236ddaa6bb32a931`, merging PR #4137 (`fad15e4b...`). The change stops assigning synthetic actors to global `Series` catalog objects while retaining attribution on `SeriesBook` relationships.
- No change is indicated. Unfathomably already treats actorless BookWyrm `Series` records as collection resources rather than user posts, and regression coverage asserts that no timeline status is created. The item-level actor data remains available in the stored collection representation.

### Mastodon

- `5204e8ab940f870dbf13863ee92c48febfc4eedb`, “Status redesign: Allow meta to be nullable (#41165),” makes attachment metadata optional and guards media-specific reads.
- No change is indicated. FE wire schemas normalize missing or malformed attachment `meta` to an empty value; aspect-ratio helpers check for usable finite positive values; media rendering guards optional image, color, and duration fields. Existing coverage includes video media without metadata.

### Bonfire ValueFlows and Social

- ValueFlows main: `95039de2a043a80bd68ed2ef0c2b31bee8427599` (`misc`). Its relevant update behavior preserves omitted provider/receiver fields while allowing explicit `nil` to clear them.
- Social main: `70ad65ac40e5aa179cd6d339a293fee6602f176c` (`tests`). The reviewed diff adds production-shaped blocking tests and a settings-read benchmark; it does not change runtime behavior.
- No change is indicated. BE object updates merge incoming keys into existing JSON, preserving omitted fields and retaining explicit `nil`. The coordination lifecycle update changes only the completion field on the existing intent map, preserving its other values.

### Pleroma

- The current upstream dependency change bumps `pleroma_captcha` from `1.0.3` to `1.0.4` for OpenBSD/FreeBSD build compatibility.
- No change is indicated. The canonical BE dependency and lockfile already resolve `pleroma_captcha` to `1.0.4`.

### NeoDB

- Main head `5a6fd10bd628707299cfefbab74d55f4c6faaadd` is a Weblate Portuguese translation update across locale files; it has no runtime behavior to transfer.
- `46d9c4251f98cd04ccf616518190903d54bcae9f` parses the podcast episode page's `?last=` value as a datetime and ignores malformed values rather than passing arbitrary text to the database filter.
- No change is indicated. Our podcast path imports RSS/Atom items as native objects and does not implement NeoDB's paginated HTML episode-list endpoint or its `?last=` date cursor. Adding a similar parameter parser without a corresponding endpoint would be unrelated code.
- `a945c3fa09b6a69e20daceb345d2de36700987b0`, signed actor refresh during account migration, is already covered by the existing default signed actor-fetch path and prior audit disposition.

## Not closed in this batch

- Iceshrimp commit `feee759dc4e8b54c96917a82da654589f490c5cb` (`Always enforce secureMode`) remains unreviewed. The official repository/API/patch endpoints returned a sign-in page instead of source. No behavior was inferred from the title.
- Akkoma's official host explicitly serves anti-automated-scraping decoy content. No automated endpoint probing, mirror bypass, or commit inference was performed. Its current-head review remains open until source is available through a permitted route.

## Result

No BE or FE source change was justified by the accessible patches in this
batch. This is a scoped batch disposition, not completion of the full matrix
current-head audit. The inaccessible Iceshrimp and Akkoma reviews remain
separate open items.
