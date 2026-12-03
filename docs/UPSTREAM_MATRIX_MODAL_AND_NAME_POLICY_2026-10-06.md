# Native modal and display-name policy comparisons

Checkpoint: `native-api-ui-102`. The overall matrix goal remains incomplete.

## Modal touch surface

Mastodon `3640cbe10c3de6f0e8313280bfc62b50f6b3cdba` removes pointer
transparency from its overflowing modal surface. Our padded dialog wrapper
had the same hit-testing pattern.

The native adaptation keeps that wrapper hit-testable and dismisses only
when the wrapper itself is clicked. Descendant clicks remain owned by their
controls. The existing close path still enforces captcha and unfinished-post
discard confirmation.

Seven new regression cases and 35 existing modal/search cases pass. Strict
lint passes on both changed FE files. Both padding regressions fail against
the frozen original owner. Real WebKit touch scrolling remains a browser
qualification requirement, not a claim supported by jsdom.

## Display-name disclosure

Discourse `dc24a92d9d4209e45756917b546c4f84f3078da1` suppresses its
notification full-name field when the operator disables names.

Unfathomably notifications use the public account serializer, whose display
name is the public profile name or nickname. No equivalent hidden-name
setting was found in the native BE/FE policy comparison. Removing public
aliases would invent a different policy, not repair that disclosure boundary.

If a name-suppression policy is added later, enforce it in API serialization.
Hiding text in the frontend alone is not privacy protection.

## Search keyboard activation

Mastodon `28449caf2ed918a72c36b82ecb73e7320ca02972` bridges asynchronous
route autofocus with a temporary input inside the navigation click.

Our Explore route does not request autofocus. Users focus its normal input
directly, and clearing a query already restores that input's focus
synchronously within the click. No temporary input or unintended keyboard
opening was added.

## Evidence and remaining gates

Detailed primary/source hashes, native exits and scoped results are retained
in `native-102-qualification.json`. This batch kept one 11,461-byte source
preimage and did not copy source/dependency/build trees or rebuild artifacts.

Consolidated release qualification, real-browser soak and B-to-A HA
deployment remain open. The live deployment is not this staged checkpoint.

