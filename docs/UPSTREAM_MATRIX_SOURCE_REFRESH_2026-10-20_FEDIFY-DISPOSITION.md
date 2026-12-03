# Matrix source review: Fedify inbox and WebFinger fixes

Review date: 2026-10-20

## Inbox context replay changes

- [`ae36326a317b3782fcc80497610dadcbecab9ffe`](https://github.com/fedify-dev/fedify/commit/ae36326a317b3782fcc80497610dadcbecab9ffe), `Check contexts linked from context documents`: includes contexts named by a remote context document's HTTP `Link` header when calculating whether an authenticated JSON-LD interpretation can be replayed.
- [`ec55aa2215644961b8411faca3d0ffe221e362ed`](https://github.com/fedify-dev/fedify/commit/ec55aa2215644961b8411faca3d0ffe221e362ed), `Process activities whose contexts can't be queued`: processes immediately when a JSON-LD context came from a shared static cache and cannot be captured for a worker to replay.

Disposition: no direct port. Unfathomably's Data Integrity Proof verifier uses
JCS canonicalization and explicitly does not dereference arbitrary proof URLs
or remote JSON-LD contexts. The reviewed trust boundary therefore does not
depend on a context document remaining stable between authentication and an
asynchronous inbox worker. Adding Fedify's snapshot/replayability mechanism
without a JSON-LD expansion path would add machinery without closing a current
gap.

## WebFinger response-shape changes

- [`110e47e406593099013609dc88aeb0d26fe2347a`](https://github.com/fedify-dev/fedify/commit/110e47e406593099013609dc88aeb0d26fe2347a), `Reject a JSON array WebFinger response body`.
- [`01f17a77404a17200624c544ea2661585b40c1ff`](https://github.com/fedify-dev/fedify/commit/01f17a77404a17200624c544ea2661585b40c1ff), `Reject a literal null WebFinger response body`.

Disposition: production behavior already rejects any successfully decoded
non-map JSON value with `{:error, :invalid_webfinger}`. Added regression cases
for array and `null` bodies so this behavior remains explicit. No parser
behavior change was needed.

## Qualification status

Focused test execution remains to be recorded for this change. No deployment
was performed as part of this source review.

## Qualification attempt - 2026-10-21

The focused test is `test/pleroma/web/web_finger_remote_json_shape_test.exs`.
It did not reach test execution. PowerShell stopped while compiling `:gun`
because `erlang.mk` requires `uname`; the Git Bash retry split the checkout
path containing spaces into Make targets and emitted circular-dependency
errors before compilation. The pinned Midcom SSH probe timed out, and WSL is
not installed. These are runner/toolchain failures, not evidence of a product
test failure. Keep the WebFinger change unqualified until the focused test
runs on a supported Linux runner. No source change or deployment was made.