# Fedify and Ghost ActivityPub follow-up review

## Fedify PR #1299

The PR separates authenticated principals from a declared ActivityPub actor
and permits actorless FEP-7aa9 FeatureRequest activities only when their
requester is authenticated and the activity ID belongs to that principal.
Its feature-interaction verifier also fetches the collection by ID and checks
its authoritative owner.

The local direct HTTP-signed path already derives an omitted requester only
from the verified signature identity, requires the activity ID to share that
identity's web origin, fetches the collection identified by the request, and
rejects aliases or collections with another or multiple owners. Existing
FeatureAuthorization and inbox/controller tests cover those ownership paths.

No generic authentication-evidence framework was copied. The local Data
Integrity Proof verifier requires an explicit actor and that actor's exact
assertion key. A proof-only or relayed actorless request therefore remains
unsupported; treating an unverified key URL or relay signer as the requester
would weaken identity binding. Revisit only as a distinct, asynchronous
principal-authentication design.

## Ghost ActivityPub commit

Ghost commit `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3` stops serializing a
caught post-deletion exception into its API's 500 response. The local analogous
admin status-delete route uses `AdminAPI.FallbackController`, whose generic
500 response omits exception data; `ErrorView` logs the internal reason and
returns only a generic detail in production. No local code change is needed.

## Remaining matrix work

The Lemmy per-community vote-policy change remains a cross-layer product
candidate. The current-head and historical SHA receipt joins remain
incomplete; this review does not change their aggregate counts.
