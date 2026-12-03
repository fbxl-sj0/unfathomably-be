# Matrix current-head review: Discourse, Ibis, and Mbin

Checked official repository APIs on 2026-10-20. These are tip-commit
dispositions only; they do not close the wider platform lanes or seven-day
windows.

- [Discourse `649f6820834e997c3ddcf6a77ebcbf6cb0c67b26`](https://github.com/discourse/discourse/commit/649f6820834e997c3ddcf6a77ebcbf6cb0c67b26)
  replaces Mermaid/Graphviz source in Discourse email bodies with a link to the
  post. The Graphviz-specific plugin hook has no equivalent local renderer or
  email content path to port; no runtime change selected.
- [Discourse ActivityPub `d89d1b0131bbce4dc4102b1409f797be39b41961`](https://github.com/discourse/discourse-activity-pub/commit/d89d1b0131bbce4dc4102b1409f797be39b41961)
  updates French translations only; no runtime change selected.
- [Ibis `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`](https://github.com/Nutomic/ibis/commit/4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5)
  moves documentation and updates Markdown-guide links; no runtime behavior
  change selected.
- [Mbin `9597a5d3685e0e79e538a61fb0b69816da9c852a`](https://github.com/MbinOrg/mbin/commit/9597a5d3685e0e79e538a61fb0b69816da9c852a)
  factors duplicated Twig layout styles into reusable classes and adds
  notification row identifiers/tests. The FE already uses shared utility
  classes and React-owned notification components; the Twig refactor does not
  map directly. No runtime change selected.

The Hubzilla addons tip is tracked separately in
`UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_HUBZILLA_ADDONS.md`; its recipient
normalization is already supported locally and now has a regression test.
