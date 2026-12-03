# Iceshrimp.NET current-head patch review

- Repository: `iceshrimp/Iceshrimp.NET` on `iceshrimp.dev`.
- Current head retrieved from the public Forgejo API: `24b98730cc438e849e4749c9eac4443c39fd7505`, dated 2026-10-23, signature reported verified by the API.
- Subject: `[docker] Remove ca-certificates patches due to upstream updates`.
- Its parent is `6ec06d40161368f358826e81621e5398a87aa09f`, `[docker] Also patch ca-certificates for non-CI builds`.

## Exact change and disposition

The current commit removes one `RUN apk add --no-cache --no-progress ca-certificates` line from each of `Dockerfile` and `.docker/dotnet-runner-10.0.Dockerfile`; it has zero additions and two deletions. The parent had added those lines so non-CI Alpine builds also received the then-needed CA bundle update. The current upstream change relies on updated upstream images instead.

No port is appropriate. Unfathomably BE's image is based on Ubuntu 22.04, not Alpine, and both its build and runtime stages install `ca-certificates` and enforce package version `20260816ubuntu0.22.04.1` or newer. The platform-specific `apk` workaround does not transfer; the local explicit floor protects the required certificate baseline without depending on an image's implicit package freshness.

## Evidence and limits

- Official public API head and parent metadata: `https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/commits?limit=5`.
- Official current/parent Dockerfile contents were compared via the public contents API; only the two CA-package install lines differ in the named files.
- Local comparison: canonical BE `Dockerfile` uses `ubuntu:22.04` and checks the CA package floor in both build and runtime stages.
- No product source changed. No build, tests, image publication, deployment, or live service changes were run for this candidate.
- This exact SHA is patch-reviewed; no matrix count is decremented until it is joined to an exact predecessor-head receipt.

<!-- end of Iceshrimp.NET current-head patch review -->

## Iceshrimp patch-access reconciliation (2026-10-22)

The current Iceshrimp.NET `dev` head is `24b98730cc438e849e4749c9eac4443c39fd7505`, parent `6ec06d40161368f358826e81621e5398a87aa09f`. The commit-detail HTML/API endpoint returned sign-in HTML, but the official public Contents, Git Trees, and Git Blobs endpoints exposed the exact changed objects. Comparing parent and head confirms precisely two changes: remove `RUN apk add --no-cache --no-progress ca-certificates` from the root `Dockerfile` and from `.docker/dotnet-runner-10.0.Dockerfile`. The second file's blob diff contains only that removal; the root Dockerfile contents confirm the same removal. This resolves the conflicting earlier access notes; patch-level review is complete.

Disposition is unchanged: this reverses an Alpine-specific workaround after upstream image updates. Unfathomably's canonical BE image uses Ubuntu and explicitly installs/enforces its CA package version, so there is no equivalent line to remove and no source change is warranted.

Primary-source evidence:
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/commits?sha=dev&page=1&limit=2
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/contents/Dockerfile?ref=24b98730cc438e849e4749c9eac4443c39fd7505
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/trees/9c9a428b372cea453387c48597649dc5cfc0b17c?recursive=true
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/blobs/82111ad13e74cd7e3f55acdf48cb1e6d4c6c3292
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/blobs/a41a5c6102359fd1852a9e29ec26617c6bb0cac0