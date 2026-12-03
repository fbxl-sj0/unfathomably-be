# WordPress ActivityPub remote-link safety

Upstream change: WordPress ActivityPub PR #3715, “Improve handling of remote
follow and reply links”. Merged head: `eed57a980314e57e18d97ebd4c1a466c45ba39d6`.

Source: [WordPress ActivityPub PR #3715](https://github.com/Automattic/wordpress-activitypub/pull/3715)

## Finding and disposition

The upstream change treats remote WebFinger intent templates as untrusted at
both storage and browser-navigation boundaries. That applies directly here:
Unfathomably's WebFinger parser accepted remote OStatus `subscribe_address`
values verbatim, the backend used them in external redirects and returned
expanded URLs from `/api/v1/pleroma/remote_interaction`, and the frontend opened
the returned URL.

The BE now accepts a subscribe template only when it is a valid absolute HTTP
or HTTPS URL with a hostname, no user information, no surrounding or embedded
control whitespace, and a parseable normalized origin. The same check is used
for both JRD and XRD parsing. Unsafe links are omitted, so existing controller
fallbacks remain in effect and valid sibling links are not discarded.

The FE independently validates the API URL before dispatching success or
opening a new tab. Invalid URLs remain in the modal and produce a visible
error. Existing `noopener,noreferrer` behavior is preserved.

Regression coverage was added for unsafe schemes, relative and protocol-relative
templates, missing authorities, credential-bearing URLs, valid links adjacent
to invalid siblings, and the XRD fallback path.

## Qualification

Tests were not run in this pass. Backend qualification remains subject to the
known Windows `majic` native dependency limitation; FE and BE changes should be
qualified in the supported CI environment before release.
