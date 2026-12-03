# Native route workflow checkpoint, 2026-10-06

This checkpoint records native frontend implementation lessons from the retained
Wanderer aggregate. It does not close that aggregate or claim a live deployment.

## Additional primary evidence

Six new blocks were read from the hash-verified 305-block primary diff:

- Browser/server GPX XML parsing and GPX model serialization.
- Trail form update and upload endpoints.
- Private share target/actor guards.
- Remote trail synchronization and cached-record fallback.

Together with the earlier ten selected workflow blocks, 16 of 305 blocks have
explicit selected-read evidence. The remaining blocks and native comparisons
are still required. Do not equate one reviewed workflow with a reviewed release.

## GPX import improvements

The native reader now recognizes GPX 1.0, GPX 1.1, and legacy namespace-free
roots. It selects structural tracks/routes and their direct point children;
foreign extension names or GPX-looking geometry inside extension payloads do
not become a route merely because a local element name matches.

Comments, CDATA, and processing instructions remain literal text. A bounded
lexical declaration check rejects real DOCTYPE/ENTITY declarations before DOM
parsing without deleting or rejecting inert text. Browser parse errors are
recognized by their error namespace instead of any arbitrary `parsererror`
element in an opaque extension.

Existing file, point, segment, and preview bounds remain. Numbers must be
decimal/scientific values, not JavaScript hexadecimal/binary/octal literals.
Overflowed elevation totals are omitted, not advertised as Infinity. Both
embedded and filename-derived titles are bounded without splitting Unicode
surrogate pairs or allocating an array for a potentially large XML name.

These are frontend metadata safeguards, not a substitute for backend upload,
authorization, media provenance, or remote-fetch security controls.

## Native editing behavior

- Each route/account pair owns its edit session. Navigation cannot carry an
  open draft into another object or account.
- Opening reads current cached data; canceling discards the old draft. Ordinary
  same-route refreshes do not replace an open user draft.
- Untouched recorded start times and durations retain their exact values rather
  than being rounded through minute-level controls. Distance retains decimals.
- Saving preserves current attachments, content warnings, and audience. A
  background change from public to private is not reversed by the form.
- An author hint cannot override the cached status author. Server authorization
  remains required independently of this presentation guard.
- Concurrent submissions coalesce. Failed saves retain the current draft and
  allow retry; departed failed mutations produce generic user feedback without
  contaminating the new route's form.
- Successful persistence and subsequent view refresh have separate outcomes.
  A failed view refresh does not falsely report that the mutation failed.

## Lessons not copied blindly

Wanderer's private cross-instance share restriction follows from its own peer
storage behavior. Do not copy a blanket restriction over Unfathomably's existing
audience-addressed private ActivityPub delivery. Compare native authorization,
recipient visibility, and share-target immutability at the real server boundary.

Likewise, do not serve an arbitrary same-ID cached object after actor resolution
fails. A cached fallback must remain bound to canonical object/actor authority,
have usable hydrated content, and not bypass private-profile, blocked, forbidden,
or deleted-object outcomes. Those full native server comparisons remain open.

## Focused qualification

| Required file | Passing cases |
| --- | ---: |
| Existing route metadata coverage | 19 |
| New XML/namespace/numeric boundaries | 17 |
| New native route edit workflows | 16 |
| Total | 52 |

All required files were registered exactly once, with no mandatory skips.
There are 33 new regression cases. Four changed source/test owners pass strict
lint. Proof is retained in `native-130-route-scoped-qualification.json`, its
manifest, test report, strict log, and final owner snapshots.

Full browser route/map/import behavior, native server authorization and update
concurrency, foreign wire/matrix testing, all retained aggregate comparisons,
consolidated release/dependency/vendor/security/migration/cache gates, HA
deployment, and authenticated/anonymous ten-minute browser/backend soaks remain
unfinished. The focused editor tests use a mocked API, not production writes.

No source clone, additional dependency tree, app build, full backup, database
copy, production test write, or deployment was performed for this checkpoint.

<!-- end of UPSTREAM_MATRIX_NATIVE_ROUTES_2026-10-06.md -->
