# Manyfold 0.150 security review

Reviewed against the upstream release and pull-request diffs on 2026-10-19.

## RFC 9421 integration

Manyfold PR [#7118](https://github.com/manyfold3d/manyfold/pull/7118) switches
the `fedipub` dependency from a released gem to its main branch, where RFC 9421
signing and verification were available. Unfathomably already implements a
bounded ActivityPub profile for RFC 9421, including body-digest validation,
RSA and Ed25519 signing paths, authority-scoped negotiation, and legacy
signature compatibility. Replacing that code with a Rails-oriented dependency
is not appropriate.

## Moderator credential boundary

Manyfold PR [#7119](https://github.com/manyfold3d/manyfold/pull/7119) prevents
moderators from changing administrator settings, including passwords. The
matching Unfathomably credentials endpoint accepts the
`users_manage_credentials` privilege for moderators, but previously did not
compare the target account's role before applying the update. The default
moderator privilege list includes this capability, so a moderator could reach
the endpoint and change an administrator's account credentials.

The endpoint now rejects moderator-to-administrator credential updates while
retaining moderator access to ordinary accounts and administrator access to
both roles. Regression coverage checks that the ordinary-account update still
works and that rejected administrator email/password changes leave the stored
credentials and password-reset state unchanged.

## Remaining authorization changes

Manyfold PR [#7121](https://github.com/manyfold3d/manyfold/pull/7121) scopes a
file-conversion lookup to the already-authorized parent model and requires the
parent's conversion permission. Unfathomably has no equivalent model-file
conversion endpoint or queued file-conversion operation, so there is no
corresponding lookup to patch. This is an architecture-specific fix, not an
unreviewed local nested-resource path.

Manyfold PR [#7129](https://github.com/manyfold3d/manyfold/pull/7129) fails
closed when an action has no OAuth-scope mapping and binds owner-scoped client
credentials to the application owner. Unfathomably uses explicit
controller/action scope plugs rather than an action-to-scope resolver. Its
app-only grant intentionally has no resource owner, and token creation checks
the requested scopes against that nil-user state, rejecting administrative
scopes. The foreign mapper and owner assignment do not transfer directly; no
local bypass was established.

Manyfold PR [#7150](https://github.com/manyfold3d/manyfold/pull/7150) resolves
associated creators and collections through permission-filtered queries
instead of accepting arbitrary related IDs. The local book shelf is keyed by
the authenticated user, and inbound BookWyrm collection membership separately
checks public visibility, item actor, origin, collection owner, and locked
updates. Those are the applicable ownership boundaries in this data model; no
unfiltered creator/collection deserializer exists to port.

This closes the five selected Manyfold 0.150 security changes reviewed here;
it does not claim a review of every commit in the release or completion of the
full federation matrix. The #7127 guard is implemented above; its focused test
remains unqualified because the Windows `:majic` build fails before test loading
on the unavailable POSIX `arpa/inet.h` header.

<!-- end of Manyfold 0.150 security review -->
