# Friendica addons current-head review, 2026-10-22

## Source and exact head

- Repository: `friendica/friendica-addons`, branch `develop`.
- Current head: `5d3da2218d7d46ee89a660a29be6f39218ce034a`.
- This exact add-ons head was not present in the prior patch-review receipts.
  It adds one disposition to the saved 14/54 current-ref count: 15/54 reviewed,
  39 remaining.

## Behavior changes reviewed

- `c60e919e3bfc40d5f836fa92aa7a3d14aa01384d` corrects Bluesky post records to
  use a JSON/RFC3339 `createdAt` and ATProto strong references (`uri` plus
  `cid`) for reply `root` and `parent`. Unfathomably already emits ISO-8601
  timestamps and strong references for the parent and root in
  `Pleroma.ATProto.Publisher`; no duplicate code change is needed.
- `15c0757faa0075918da2b58f327287374d0970b6` keeps the saved WebDAV password
  when the settings form submits an empty password and never echoes the stored
  secret into the form. This Friendica add-on configuration is not part of the
  local federation or media-storage path; no direct port was identified.
- `2142b91d93646031df3845cda8e719da6cd73e9a` marks Friendica's Diaspora add-on
  unsupported. This is a product-support declaration, not a protocol behavior
  fix to transplant; it does not change Unfathomably's independent Diaspora
  implementation.

No BE/FE product source or release changelog was changed for this lane. No
tests, build, or deployment were run.

Primary sources:

- [Friendica addons current head](https://git.friendi.ca/friendica/friendica-addons/commit/5d3da2218d7d46ee89a660a29be6f39218ce034a)
- [ATProto post improvements](https://git.friendi.ca/friendica/friendica-addons/commit/c60e919e3bfc40d5f836fa92aa7a3d14aa01384d)
- [WebDAV password handling](https://git.friendi.ca/friendica/friendica-addons/commit/15c0757faa0075918da2b58f327287374d0970b6)
- [Diaspora add-on support status](https://git.friendi.ca/friendica/friendica-addons/commit/2142b91d93646031df3845cda8e719da6cd73e9a)
