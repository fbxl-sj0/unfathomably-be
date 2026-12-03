# Native AT Protocol quote references

This checkpoint implements the retained native comparison for Fedify runtime
primary `bb645217090301e4fbb8e9d51da9280e47222fac`. The complete primary and its
changelog-only companion were read during checkpoint104; this implementation
does not count another reading of the same commits.

## Native gaps found

The old bridge reconciler understood ordinary record strings and `id` objects
for most quote aliases, but not scalar JSON-LD `@id` and `@value` forms. It also
missed the legacy `quoteURL` alias and quote Link targets. More importantly, it
treated an optional quote as a mandatory reply/interaction reference: a missing
native projection could reject the entire enclosing post. It resolved shadowed
aliases even when a canonical quote or an explicit withdrawal already existed.

The reconciler now selects the first present direct quote field using the same
precedence as CommonFixes. When no direct field exists, it resolves only the
first supported quote Link. Scalar references remain bounded, native identities
still pass the existing AT Protocol record validator, and mapped quotes use the
existing native ActivityPub object identifier. The generic ObjectID type remains
HTTP-only; actor identity and signature resolution are not widened.

Fedify's URL wrapper percent-encodes the opaque native URI suffix. Optional
quotes can decode that representation once, but only when the existing native
post validator accepts the result. Generic canonical-reference and ObjectID
behavior are unchanged; this is not a general identity/URI decoding relaxation.

An optional native lookup error preserves the wire reference for CommonFixes
to validate or drop. It does not reject the post, invent a replacement quote,
or synthesize a null withdrawal. Mandatory replies and interaction targets keep
their existing strict failure contract. Create and Update objects are handled;
the existing downstream Update authorization and quote-mutation policies still
decide whether an update is allowed.

## Qualification boundaries

The focused tests use real private database mappings and CommonFixes, with
network resolution disabled or replaced at the native Bridge boundary. They
cover direct aliases, JSON-LD scalars, quote Link targets, canonical precedence,
withdrawals, missing/transient targets, malformed inputs, Updates, BookWyrm
passages and unchanged ObjectID restrictions. Existing bridge reconciliation
tests remain part of the green gate.

The initial baseline had a test helper/import naming conflict, corrected before
any behavior result was used. The executed baseline had 19 quote-behavior
failures and one incorrect mandatory-reply tuple expectation; that expectation
was corrected rather than changing the production reply contract.

This does not prove every real-router, consent, revocation, private-quote,
late-hydration or browser workflow. Unmapped optional references can be omitted
from the local quote field after CommonFixes validation; no automatic deferred
quote repair is claimed. Consolidated release qualification, protocol matrix,
HA deployment and browser/backend soaks remain required.

<!-- end of UPSTREAM_MATRIX_NATIVE_QUOTES_2026-10-06.md -->
