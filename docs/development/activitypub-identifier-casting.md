# ActivityPub identifier casting

The shared ObjectID Ecto type preserves valid HTTP identifiers exactly.
It does not trim, decode, normalize or truncate signed identities.

## Authority and text boundaries

- Reject invalid UTF-8 and literal whitespace/control bytes before URI parsing.
- Reject nonempty and empty userinfo, including a bare credential separator.
- Require a nonempty HTTP(S) authority and a destination port from 1 to 65535.
- Check the original authority because URI.parse can retain a malformed port
  as hostname text or collapse empty userinfo to nil.
- Require bracketed IPv6 hosts to parse as actual IPv6 addresses.
- Preserve encoded octets, query strings, fragments, Unicode paths and long
  opaque identifiers. Storage and index limits remain separate boundaries.

## Qualification

The original caster failed 14 of 26 boundary cases. The repaired source passed
the 583-case validator/signature cohort, including 23 new identifier cases.
All seven source, selection, format, database, compile, test and teardown phases
passed. The private database stopped and no owned namespace processes remained.

Source foundation SHA256: 7a7d89dd41c0add190b2327ae1d43261cd02bc250d5f76198acf3e5064c3ba7c.
Test report SHA256: 1f3a280ec31230e7e974bed391b5d641f005c082969237a6d29c8fcea3afa6ec.

The complete all-priority warning, consistency and readability gate passed
with zero gated issues. The 3418 design/refactoring baseline is retained
separately and is not claimed as a fresh design-clean scan.

## Scope limits

This is not portable FEP-ef61 gateway support or a complete PostgreSQL index
budget audit. Valid identifiers can exceed a particular stored/indexed field
budget; callers must reject such writes cleanly rather than truncate an identity
or silently turn a reply into a root post. The remaining indexed-reference and
mention-storage assessment is still open.

Focused qualification is not full stock-platform or browser-soak proof.

<!-- end of activitypub-identifier-casting.md -->
