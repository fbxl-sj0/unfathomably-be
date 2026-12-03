# Upstream Matrix Patch Review: Batch N

Date: 2026-10-23

Scope: exact current-head commit diffs from the refreshed 54-ref matrix. This
note records patch-level dispositions only; resolving a repository head does
not mean its full history has been audited.

## Reviewed exact heads

- Ibis `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5` moves documentation and
  Markdown-guide links into the repository. This is an upstream documentation
  correction and has no runtime behavior to port.
- XWiki ActivityPub `808ff9cc4af29b4e298eee8ee152da7c373e66f5` advances Maven
  release metadata to the next snapshot. No federation behavior changes.
- NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87` keeps uploaded image
  dimensions consistent if EXIF orientation rewriting fails. Unfathomably
  already obtains display dimensions independently from optional preview
  generation and retains them when auto-orientation or blurhash generation
  fails. `media_image_driver_test.py` covers this failure path, so no duplicate
  patch is warranted.
- Friendica addons `ce153ff6fe43bd21f08972acdd25e504bb6e2959` stops a WebDAV
  settings form from echoing its saved password to the browser and retains the
  stored password when the field is left blank. The security principle is
  relevant, but the patch is for a single HTML settings form. Unfathomably's
  ConfigDB API returns values through an `admin:read`-scoped API and its update
  contract is shared by many dynamic configuration values. This is not a safe
  one-for-one port; any broader secret redaction needs an explicit secret-field
  contract and a non-destructive blank/clear update flow.
- WriteFreely `5d1bc057e86aafb6888bf301376b46ea5e0620e7` validates embedded IPv4
  addresses in IPv6 transition/translation ranges and rechecks every dial,
  including redirects. The local outbound policy already denies 6to4, Teredo,
  deprecated IPv4-compatible, and local NAT64 forms; IPv4-mapped/translated and
  standard NAT64 addresses inherit the embedded IPv4 policy. The HTTP adapter
  pins the resolved destination, while public-address middleware validates
  each redirect. Existing address and wire tests cover these paths; no weaker
  upstream behavior should be copied.

## Not reviewed: repository identity unresolved

- Gancio `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f`: the guessed GitHub
  repository returned 404. The hash remains unresolved until its canonical
  forge/repository is identified.
- Iceshrimp JS `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`: the guessed GitHub
  repository returned 404. The hash remains unresolved until its canonical
  forge/repository is identified.
- WAFRN `eb538e20402244b9335f6548369cb658d8beb9da`: the guessed GitHub
  repository returned 404 and commit-hash search found no repository. The hash
  remains unresolved until its canonical forge/repository is identified.

## Sources

- [Ibis commit](https://github.com/Nutomic/ibis/commit/4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5)
- [XWiki ActivityPub commit](https://github.com/xwiki-contrib/application-activitypub/commit/808ff9cc4af29b4e298eee8ee152da7c373e66f5)
- [NeoDB commit](https://github.com/neodb-social/neodb/commit/3cee2101a0cbef4c9b66920cf39df91519db3c87)
- [Friendica addons commit](https://github.com/friendica/friendica-addons/commit/ce153ff6fe43bd21f08972acdd25e504bb6e2959)
- [WriteFreely commit](https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7)
