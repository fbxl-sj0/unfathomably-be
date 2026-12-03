# microblog.pub SourceHut mirror recheck - 2026-10-24

## Evidence

The official GitHub repository README says development happens on SourceHut
and GitHub is only a mirror. Its `v2` commit history currently displays
`9c8693e` ("Quick hotfix for retries", 2023-07-14) as the latest commit.
That prefix matches the saved matrix head
`9c8693ea555d6363c8e56798df640489fa6b4f44`.

## Disposition

This corroborates that the saved SHA is current on the official GitHub mirror,
but it does not prove that SourceHut has no newer commits. The canonical
SourceHut ref endpoint returned HTTP 418 in the earlier refresh, and the web
reader is blocked from that host. Keep the SourceHut project head unresolved;
do not count this as a completed patch review or advance the matrix CSV.
No code or changelog change is warranted from mirror inactivity alone.

## References

- Official repository and canonical-host statement:
  https://github.com/tsileo/microblog.pub
- Official `v2` commit history:
  https://github.com/tsileo/microblog.pub/commits/v2/

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_SOURCEHUT_MIRROR_RECHECK.md -->
