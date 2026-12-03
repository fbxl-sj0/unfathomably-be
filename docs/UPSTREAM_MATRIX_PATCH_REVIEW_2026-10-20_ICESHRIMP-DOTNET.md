# Iceshrimp.NET current-head patch review

- Repository: `https://codeberg.org/iceshrimp/Iceshrimp.NET`
- Branch/head: `dev` / `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`
- Reviewed: 2026-10-20
- Exact diff: two localization resources change “Update required!” to “Client update required!” in English and French.
- Disposition: no Unfathomably code change. This is product-specific UI wording, not a federation protocol, data-model, or client API behavior change.
- Retrieval note: the depth-one commit appeared as a root because its parent was omitted. Fetching one parent level exposed the exact two-file diff. The earlier `upload-pack: not our ref` note is superseded; this review is no longer partial.
- Scope: this closes the Iceshrimp.NET current-head patch receipt only. It does not close its wider matrix lane or change the overall matrix completion count.
