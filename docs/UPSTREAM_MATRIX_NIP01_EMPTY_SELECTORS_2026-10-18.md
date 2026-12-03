# NIP-01 empty selector arrays

## Upstream finding

NIP-01 now states that an empty `ids`, `authors`, `kinds`, or tag-selector
array cannot match an event and must not be treated as an omitted selector.
The clarification was merged in
[nostr-protocol/nips commit 37db639](https://github.com/nostr-protocol/nips/commit/37db639582d857e12468dcccd99b2c7f1d657da9).

## Local adaptation

Unfathomably is a Nostr relay client. Its one-shot request boundary already
rejected a request with no filter objects, but it did not reject individual
filter objects containing empty selector arrays. Such an object is
unsatisfiable by specification, and a non-conforming relay could treat its
empty selector as absent and return an unnecessarily broad result set.

The relay client now discards only unsatisfiable filter objects. Valid sibling
filters are preserved, a one-shot request with no remaining filters returns
`:empty_filters`, and a refresh that loses every filter closes prior
subscriptions without opening a broader query.

Regression coverage is in `test/pleroma/nostr/relay_connection_test.exs`.
Qualification and deployment are pending; no external relay or production
service was contacted by these changes.
