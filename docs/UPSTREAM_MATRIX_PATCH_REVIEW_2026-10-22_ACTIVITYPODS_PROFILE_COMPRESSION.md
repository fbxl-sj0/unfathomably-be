# ActivityPods current-head patch review: profile image uploads

- Repository: `assemblee-virtuelle/activitypods`, branch `master`.
- Current head and reviewed SHA: `447325b127c7325b0be1d0a9dbc2783ca0c436e9`.
- The patch compresses profile photos before create/update uploads. Its helper converts oversized raster images to JPEG on a white canvas, with a 200 KiB target.
- Local equivalent already exists: account avatar editing uses `useImageField` with a 400 by 400 pixel bound and a 200 KiB byte target; onboarding uses the same resize utility. Group create/update uses `prepareGroupAvatar` with the same limits.
- No source port was made. Replacing the local image pipeline with the upstream helper would duplicate existing limits and could flatten transparency or alter supported image formats unnecessarily.

# end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_ACTIVITYPODS_PROFILE_COMPRESSION.md
