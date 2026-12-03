# Current matrix-patch reconciliation: 2026-10-23

This note tracks current-head patch work separately from the historical
2025-2026 commit ledger. The legacy ledger has its own cursor and receipts.

## Current patch status

- Retire the earlier `51/54` and `52/54` aggregate claims. Batch BW corrected
  the inventory to 52 behavior lanes, 52 mapped repositories, and 53 ref rows
  because Streams has two tracked branches. FediGroups is an unmapped
  candidate, not another repository lane.
- The exact reviewed-SHA-to-current-head join is incomplete. Do not assert a
  matrix-wide reviewed numerator or percentage until that join is reconciled.
- The latest scoped head dispositions are recorded in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_RECENT_HEADS_183604Z.md`.
- Block-synchronization migration: adopted into the current-patch candidate,
  not the historical ledger. The candidate's bounded focused run recorded 69
  passed and 0 failed. The live database migration remains unapplied; the
  separate migration-protection handoff is still authoritative.
- Iceshrimp: reconciled to the canonical
  `https://iceshrimp.dev/iceshrimp/iceshrimp` repository, `dev` branch, at
  `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`Release: v2026.5.5`). The
  same hash is the previously reviewed head; the similarly named
  `Iceshrimp.NET` Codeberg repository is a separate codebase and is not a
  valid substitute for this matrix row.

## Iceshrimp security-series dispositions

- Kept local image-dimension protections, blocked-user notification filtering,
  scoped admin authorization, and the eMudhra certificate denylist; these
  already have local implementations and regression coverage in the current
  candidate/source line.
- Confirmed password-reset IP/identity/completion rate limiting and the
  moderator-to-moderator password-reset restriction in local code and tests.
- Did not copy Iceshrimp's unconditional `secureMode` behavior. Our fetch
  policy remains an explicit deployment/security setting because making it
  unconditional would reject peers the current federation implementation is
  designed to support.
- Classified WebAuthn/passkey authenticator-data and key-lifecycle changes as
  Iceshrimp-specific: Unfathomably exposes TOTP MFA, not the corresponding
  WebAuthn credential workflow. No compatible local passkey path was found in
  this review.
- Classified the Bull dashboard, RSS widget URL-scheme guard, and sign-in
  history-header cleanup as application-specific surfaces, not transferable
  federation behavior. The local OAuth failure path uses a generic invalid
  credentials response; MFA-required handling remains a distinct challenge.
- No additional source change was justified by this Iceshrimp series.

## Remaining current-patch rows

- The WAFRN `main` merge `eb538e20402244b9335f6548369cb658d8beb9da` (PR #867)
  changes 50 files. Its large Blacksky/Tokimeki polls, Bluesky chat, and custom
  counterpart systems are not direct protocol-compatible cherry-picks. The
  smaller thread, mention, inaccessible-post, and ActivityPub poll changes
  remain under patch-level disposition; keep this row open until that pass is
  recorded.
- Canonical microblog.pub SourceHut history remains inaccessible from the
  available public routes (HTTP 418 on log, refs, and archive endpoints).
  The stale mirror is not accepted as canonical evidence.

The two explicitly unresolved current-patch rows remain WAFRN and canonical
microblog.pub. These row-level dispositions are not a claim that every other
reviewed SHA has been joined to the latest exact head. The historical ledger's
open-row count remains a separate measure.

/* end of UPSTREAM_MATRIX_PATCH_RECONCILIATION_2026-10-23.md */
