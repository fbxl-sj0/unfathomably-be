<!--
Project: Unfathomably upstream interoperability audit
File: UPSTREAM_MATRIX_PERSONAL_INBOX_IDENTITY_2026-10-06.md
Purpose: Record the transferable personal/shared inbox identity lesson.
Responsibilities: Native repairs, scoped evidence and remaining qualification.
Does not claim portable inbox forwarding or a completed release.
-->

# Personal inbox identity

Peer comparison: Fedify `2518e3bb163832f8150c2f186e3d59d99622ceac`.

Fedify preserves the personal recipient when queued portable deliveries have
no personal keys, rather than falling back to the shared-inbox key dispatcher.
Unfathomably has a different architecture; we reviewed its real request,
queue and signing boundaries instead of copying SDK-specific dispatch code.

## Native repairs

- Only URL path parameters select a personal inbox. A body or query nickname
  cannot turn shared delivery into personal delivery.
- Personal inbox recipients must be active local actors. Cached remote actors
  remain discovery records, not locally owned receiving identities.
- Verified and deferred jobs retain the recipient database ID and actor URI
  outside the untrusted ActivityStreams document.
- Delayed processing checks the fresh database row. Deactivation, removal,
  actor replacement and malformed IDs cannot silently become shared delivery.
- Deferred processing checks the final authenticated document's addressing,
  including when origin verification replaces the forwarded wire document.
- Personal recipients have separate job uniqueness slots. One unavailable
  recipient cannot suppress another eligible recipient's copy.
- Legacy retry paths recover the personal role and recheck addressing, but
  cannot reconstruct an identity snapshot that was never stored.
- Cached remote actor redirects use non-raising URI validation and refuse
  malformed ports and embedded credentials.

The existing publisher already rejects remote signing actors and missing
personal keys. Three new tests prove that an unrelated keyed local service
does not provide a fallback and that legacy and RFC 9421 signing retain the
supplied actor's key ID. Receiving a personal activity does not require the
recipient's private signing keys.

## Scoped qualification

- 37 new regressions and 185 existing tests: 222 passed.
- Strict Credo: 70 checks on seven changed source/test files, zero issues.
- Formatting and warnings-as-errors compilation passed.
- Original four runtime owners: 25 of the same 37 regressions fail.
- Exact ten-file qualified QA identity restored; private PostgreSQL stopped.
- Shared dependency/build caches reused; no full backups or new build trees.

Evidence: `native-112-qualification.json` and the guarded source receipt in
the audit state directory.

The successful deferred signature/forwarded-document path still needs full
pipeline qualification. This comparison stays open until consolidated release,
matrix and HA qualification. No portable-inbox capability is advertised by
this repair. No frontend runtime change was necessary.

<!-- end of UPSTREAM_MATRIX_PERSONAL_INBOX_IDENTITY_2026-10-06.md -->
