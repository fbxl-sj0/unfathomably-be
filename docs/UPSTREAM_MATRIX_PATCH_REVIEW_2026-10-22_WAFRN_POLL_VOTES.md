# WAFRN poll-vote interoperability review

Reviewed the WAFRN `main` head `eb538e20402244b9335f6548369cb658d8beb9da`
and its poll implementation, including the receive-vote handler and outbound
vote builder in PR #867:

- https://codeberg.org/wafrn/wafrn/pulls/867
- https://codeberg.org/wafrn/wafrn/src/branch/main/packages/backend/activitypub/receivePollVote.ts
- https://codeberg.org/wafrn/wafrn/src/branch/main/packages/backend/activitypub/votePollRemote.ts

WAFRN accepts poll votes only as `Create` activities containing a `Note` with
the selected option in `name` and the poll IRI in `inReplyTo`. Mastodon's
ActivityPub documentation specifies the same representation:

- https://github.com/mastodon/documentation/blob/main/content/en/spec/activitypub.md#polls

The local API and database use `Answer` objects for poll accounting. The
outbound publisher now changes only its delivery copy to the interoperable
`Note` representation, preserving the stored object and its local accounting
semantics. Added dependency-free regression coverage for conversion and
non-poll preservation. Tests were not run in this pass; deployment was not
performed.
