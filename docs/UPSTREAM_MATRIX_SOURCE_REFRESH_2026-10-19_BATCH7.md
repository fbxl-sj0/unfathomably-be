# Upstream matrix source refresh, 2026-10-19, batch 7

## ActivityPods

Source: `https://github.com/activitypods/activitypods/commits/master.atom`

The current feed head is `447325b127c7325b0be1d0a9dbc2783ca0c436e9`. The
behavioral commits screened for this batch included:

- `3a65fa06d3ade9806569d4383d78a1f7e911bcb3` keeps an ActivityPub action URL
  available as a notification email action. This exposed that our transactional
  plaintext email bodies removed anchor destinations. We now sanitize the HTML,
  decode text entities through Floki, and append validated HTTP(S) action links
  when their URLs are not already visible in the body.
- `9436e822430fff9f1528a16d1fc021c7de758dd6` avoids HTML escaping in a plain
  text email template. The corresponding local issue is covered by decoding
  sanitized HTML into text rather than passing the tag-stripper output through
  unchanged.
- `400d258c678e1fb7e4b709ffc702821cc038cc12` refreshes approximate home
  coordinates when an address changes. The local code has no equivalent
  home-location field or update flow, so there is no safe direct port.
- `2b084319cec0c17f96af9e9d67b50d8afac07c6f` rejects invalid HTTP status-line
  characters in dynamic Node status messages. The reviewed Pleroma response
  paths use static status values and have no corresponding dynamic message
  source; no direct patch was justified.
- `b8de272022eeae49d4880d7c6ba7b6a162623a47` updates SemApps/LDP integration.
  Its paging and JSON-LD assumptions do not map directly to our ActivityPub
  collection and SQL implementation; those paths already have their own bounds.
- `6a9bd20` is benchmark-only. The profile-picture compression commit and
  delegated-grant work were previously dispositioned in the 2026-10-19
  supplemental audit; existing FE upload byte limits already address the
  applicable image-size concern.

## Verification boundary

This batch adds focused email tests but does not claim they passed. The current
Windows BE test build is blocked before assertions by the vendored `:majic`
native dependency requiring POSIX `arpa/inet.h`; this environment lacks that
header. No live node or deployment was changed.
