# ActivityPods profile-picture compression

- Project: ActivityPods
- Commit: `447325b127c7325b0be1d0a9dbc2783ca0c436e9`
- Date: 2026-10-19
- Source: https://github.com/assemblee-virtuelle/activitypods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9
- Disposition: adapt the upload-boundary lesson to group avatars.

ActivityPods compresses oversized static profile pictures before sending them
to its upload API. The local FE already uses `resize-image.ts` for personal
avatars, with a 400x400 pixel ceiling and a 200 KiB target for JPEG/WebP. The
group-edit path previously enforced the pixel ceiling only, and group-create
uploads bypassed that shared resizing path.

The group create and update API hooks now run avatars through the existing
resizer before building the multipart request. This keeps the same format
fallback behavior as personal avatars: GIF/SVG are preserved, JPEG/WebP may be
byte-reduced, and unsupported or failed conversions retain the original file.
The request contract for cleared avatars and group headers is unchanged.

Focused helper tests cover configured bounds, no-file/clear behavior, and
resizer fallback. No BE behavior or source changed for this item.
