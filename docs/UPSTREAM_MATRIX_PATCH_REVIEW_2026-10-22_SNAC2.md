# Snac2 current-head review

Reviewed the Snac2 `master` head on 2026-10-22:

- `9dfdbe0c0afce61dc96d224265516640e9e510d7`: release-notes update only.
- `ba381156e0fd76b8a154d9247ae4767a9e84e680`: manual-page update only.
- `b0e5290c6febbdfee5bb7c315619ac88e48c56fe`: adds a `mastodon_api` server
  setting that disables Snac2's Mastodon-compatible HTTP routes when false.

The HTTP API toggle is a deployment-specific Snac2 option, not an ActivityPub
interoperability improvement. Unfathomably's Soapbox frontend and third-party
Mastodon clients rely on those API routes, so porting a global disable switch
would create an operational footgun without a current product use case. No
source behavior or release changelog was changed.

Primary sources:

- https://codeberg.org/grunfink/snac2/commit/9dfdbe0c0afce61dc96d224265516640e9e510d7
- https://codeberg.org/grunfink/snac2/commit/ba381156e0fd76b8a154d9247ae4767a9e84e680
- https://codeberg.org/grunfink/snac2/commit/b0e5290c6febbdfee5bb7c315619ac88e48c56fe.patch
