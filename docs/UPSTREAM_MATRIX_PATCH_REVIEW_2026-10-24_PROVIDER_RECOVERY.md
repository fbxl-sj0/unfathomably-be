# Upstream matrix provider recovery and commit review

Date: 2026-10-24

This receipt covers two provider records that were unavailable in the
2026-10-24 current-head snapshot. It does not change the historical commit
ledger.

## Friendica addons

Branch: 2026.08-rc

Head: ce153ff6fe43bd21f08972acdd25e504bb6e2959 (2026-10-16)

The canonical git.friendi.ca Gitea branch API resolves this exact head. The
GitHub mirror contains the same commit SHA. The patch changes
webdav_storage/src/WebDavConfig.php: it renders an empty password field
instead of returning a stored value, and an empty submitted field preserves
the existing password.

This is a sound secret-handling pattern, but the canonical BE has no WebDAV
implementation under lib/ or config/. No direct source port applies to
this repository.

Sources: [canonical branch](https://git.friendi.ca/friendica/friendica-addons/src/branch/2026.08-rc), [exact commit patch mirror](https://github.com/friendica/friendica-addons/commit/ce153ff6fe43bd21f08972acdd25e504bb6e2959.patch)

## microblog.pub

Branch: v2

Head: 9c8693ea555d6363c8e56798df640489fa6b4f44 (2023-07-14)

The SourceHut refs page identifies the branch head as “Quick hotfix for
retries”; the exact commit patch changes incoming and outgoing retry
termination from tries == MAX_RETRIES to tries >= MAX_RETRIES.

A case-insensitive search of canonical BE lib/ and test/ found no
analogous equality-based retry cap. There is no matching local defect to
change based on this commit.

Sources: [SourceHut v2 refs](https://git.sr.ht/~tsileo/microblog.pub/refs/v2), [exact commit patch mirror](https://github.com/tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44.patch)

## Remaining provider gap

FediGroups remains unresolved: the known GitHub and Codeberg repository paths
return 404, and the candidate Gitea API endpoint returns 403. No SHA or commit
was inferred from a mirror.

## Qualification

No product source changed in this slice, so no product test or changelog entry
was added. The current provider CSV now has exact heads for 53 of 54 entries.
