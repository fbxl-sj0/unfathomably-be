# Upstream Matrix Patch Review: Batch BK

Date: 2026-10-23

## Castling.club

- Head: `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`
- Change: dependency refresh and an npm minimum release-age policy of seven
  days.
- Local comparison: the FE pins Yarn `4.18.1` and already sets
  `npmMinimalAgeGate: "1w"` in `.yarnrc.yml`, which is the Yarn-native
  equivalent of Castling.club's `.npmrc` setting.
- Disposition: `already_implemented`; no duplicate npm configuration added.
- Sources: <https://github.com/stephank/castling.club/commit/9425d14be5c78941fbb4d5efecda6ee4dff34eb9>,
  <https://yarnpkg.com/configuration/yarnrc>

## Discourse

- Head: `faab522135f5b4a25818a9f5c14838aa240c9226`
- Change: fix admin house-ad category selection under lazy category loading by
  resolving selected category records, reusing the shared selector, and
  syncing route fields separately from the ad model.
- Disposition: `product_surface_not_present`; this is specific to Discourse's
  house-ad plugin and its admin category model. No parallel ads-admin feature
  or persistence contract is being introduced here.
- Source: <https://github.com/discourse/discourse/commit/faab522135f5b4a25818a9f5c14838aa240c9226>

## Discourse ActivityPub

- Head: `d89d1b0131bbce4dc4102b1409f797be39b41961`
- Change: French client/server translation updates only.
- Disposition: `translation_only`; no backend or protocol behavior to port.
- Source: <https://github.com/discourse/discourse-activity-pub/commit/d89d1b0131bbce4dc4102b1409f797be39b41961>

## Batch result

- Exact-head patches reviewed: 3.
- New product-code changes: 0.
- Already implemented locally: 1.
- Product-specific UI/translation changes: 2.
- Tests/builds/deployment: not run; no product code changed.
