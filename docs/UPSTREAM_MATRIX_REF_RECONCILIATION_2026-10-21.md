# Upstream Matrix Ref Reconciliation

This addendum records current source refs verified on 2026-10-21. It preserves
the dated inventory and crosswalk snapshots; use these effective refs for the
next current-head audit.

## Effective refs

- Friendica core: `https://github.com/friendica/friendica.git`, branch
  `2026.08-rc`, head
  `c0333d2a8776dd3287a0487723e15f0c9a12b687`. The host's default branch is
  `2026.08-rc`; `develop` is still present but its head is dated
  2026-08-16. The current head changes CI and documentation to use the
  Friendica forge for addons, not Friendica runtime behavior.
- Friendica addons: canonical source
  `https://git.friendi.ca/friendica/friendica-addons.git`, branch
  `2026.08-rc`, head
  `ce153ff6fe43bd21f08972acdd25e504bb6e2959`. Do not use the GitHub
  `develop` mirror as the current release-branch receipt. The reviewed head
  fixes WebDAV password readback in the addon's settings form; this is not a
  local feature to port directly.
- Wanderer: `https://github.com/open-wanderer/wanderer.git`, branch `dev`,
  head `298d3369354862d96bd1f769880a047ca90e2b2e`. `dev` is the host's
  default branch and includes later work than `main`, whose head is the
  v0.21.0 release. The latest notification fix removes a month cutoff and adds
  regression coverage. The FE does not impose that cutoff, so no port is
  selected.
- XWiki: `https://github.com/xwiki/xwiki-platform.git`, branch `master`,
  head `11c4871c5fbadc70ff9ea82d9aabc3434cf46f81`. The previously recorded
  SHA `808ff9c...` is no longer advertised by the remote. The current head
  moves heading styles from LESS to CSS and adds visual integration coverage;
  retain the old receipt as historical, but use this head going forward.

## Review follow-up

- The Friendica WebDAV patch avoids sending a stored service password back to
  its browser settings form and treats an empty replacement as "keep current".
- Unfathomably's AdminConfigView serializes ConfigDB values into its admin API
  response. Before treating that as a defect, inspect nested-secret handling
  and config-update round-trip expectations; changing this response can break
  existing admin clients. This is a tracked security review lead, not a
  confirmed vulnerability or a completed fix.

No application code was changed in this reconciliation. The four source refs
above are the effective current-head overrides for the next matrix pass.
