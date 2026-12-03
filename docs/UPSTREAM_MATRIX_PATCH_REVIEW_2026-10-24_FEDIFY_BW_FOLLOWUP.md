# Current-head review follow-up: Fedify and BookWyrm

Review date: 2026-10-24

## Baseline and scope

Continued from the saved current-head snapshot
`UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv` (SHA-256
`30E6469022DB0C032005F65B4BA6618AC5FAFD5804C8DE0BEE549EDC5D092645`). The
snapshot contains 53 refs across 52 projects. This note records only the
Fedify and BookWyrm updates examined in this slice. It does not alter the
historical commit ledger or the separate PieFed row 635 receipt.

## Fedify

The saved `main` head was `756933d07ed00530bfad3e2f05b706daff0bfb8d`; the
upstream head observed for this review was
`4648c04e91cb2911fb5dc740c887476d11db6f9c`. The intervening history included
28 commits. The security and behavior changes examined most closely were:

- `857b5e1c77b1340faffe74b1f7a510f85c33af4b` pins Node outbound connections to
  addresses that passed public-address validation.
- `a87a1d3b337ba270635aca44133397cace65ac3c` adds the equivalent pinned
  destination behavior for Bun.
- `e5ce5d2c33aa9783362b894b2b500db574392648` prevents the Fedify CLI NodeInfo
  command from fetching a private favicon destination.
- `45c344987a6e1e113e4f10ee58a15e03b64e6f63` bounds backtracking in Fedify's
  colon-heavy route-template matching.

### Disposition

No transport patch is needed for the DNS-rebinding issue. Unfathomably's
protected Hackney path validates the destination after middleware, rewrites
the dial hostname to the selected numeric address, retains the original Host
and TLS identity, and disables native redirects so each hop returns through
the guard. The Finch path uses the admitted destination as its dial target.
The existing `hackney_public_destination_test.exs` and
`finch_public_destination_test.exs` exercise public-then-private DNS answers
against socket fixtures, late middleware rewrites, and origin identity. These
tests were inspected but not run in this review slice.

The favicon issue is a different fetch boundary. Unfathomably's favicon worker
fetches the remote HTML using the public-only media pool and extracts the icon
URL; it does not fetch the icon body in that worker. Account rendering emits
the icon through `MediaProxy.url/1`, so the subsequent media request remains
under the protected media-fetch path. Fedify's CLI-specific private-icon fix
does not identify a missing server-side fetch guard in this flow.

The route-template change is tied to Fedify's router implementation. No
matching pathological route pattern was identified in the reviewed
Unfathomably API path, so no unrelated router rewrite was made.

## BookWyrm

The saved `main` head was `45c86b12d3475e1a0a52ccd25d40b1973a41f367`; the
upstream head observed for this review was
`3277c68e76d4c5a14ae94b2bd55bab8faa7ba784`. The intervening change bumps
BookWyrm's Pillow dependency from 12.3.0 to 13.0.0. Pillow is not declared by
the canonical BE or FE runtime dependency manifests, so this upstream-only
dependency update has no applicable product change here.

## Result

No source or changelog changes were justified by these two deltas. No build,
test, deployment, or live-service operation was performed. Continue the
remaining project refs from the saved CSV baseline; do not treat this small
slice as completion of the matrix audit.

## Primary upstream references

- [Fedify Node pinned-address transport](https://github.com/fedify-dev/fedify/commit/857b5e1c77b1340faffe74b1f7a510f85c33af4b)
- [Fedify Bun pinned-address transport](https://github.com/fedify-dev/fedify/commit/a87a1d3b337ba270635aca44133397cace65ac3c)
- [Fedify NodeInfo favicon guard](https://github.com/fedify-dev/fedify/commit/e5ce5d2c33aa9783362b894b2b500db574392648)
- [Fedify route-template backtracking guard](https://github.com/fedify-dev/fedify/commit/45c344987a6e1e113e4f10ee58a15e03b64e6f63)
- [BookWyrm Pillow update](https://github.com/bookwyrm-social/bookwyrm/commit/aa089c0970074a227d9d5ceed8831061957e86aa)

## Subsequent head checks and qualification correction (2026-10-24)

Six additional refs were queried against their repositories' current default-branch heads and exactly matched the saved snapshot:

- ActivityPods: `447325b127c7325b0be1d0a9dbc2783ca0c436e9` (2026-10-19)
- Manyfold: `93e78f89667cd9dcd69ba58f958b71e0f69679fe` (2026-10-23)
- Owncast: `68fac96cf70cbb45d472de1e242e3fb063c657da` (2026-10-18)
- PeerTube: `1e499b13d1ef16d1be2b2707b3e09f750764c43f` (2026-10-16)
- Mitra: `94f86de087ed287cdca364af8e24fadcd8010dc5` (2026-10-18)
- Flohmarkt: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10)

These six refs have no post-snapshot commits to port. Together with Fedify and BookWyrm, eight refs were directly checked in this continuation.

### Fedify favicon erratum

The earlier disposition above was incomplete because it compared current code without recording the repair's provenance. The canonical current-head follow-up establishes that Fedify's private-favicon finding exposed a real local gap, and the BE now sets `public_only: true` on the favicon HTML fetch. The BE changelog already records the repair. The regression assertion exists in `test/pleroma/instances/instance_test.exs`, but qualification is still open: the Windows run first failed before ExUnit because `uname` was missing; after adding Git for Windows `usr\\bin` and a temporary `R:` mapping, compilation reached `majic` and failed on missing POSIX `arpa/inet.h`. WSL has no installed distribution and Docker is unavailable here. This was an environment/build failure, not a passing or failing ExUnit result. No dependency cleanup or duplicate checkout was performed.

### SourceHut head boundary

The official public `git.sr.ht` log request for `~tsileo/microblog.pub`, ref `v2`, returned HTTP 418 in this environment. The prior receipt records `9c8693ea555d6363c8e56798df640489fa6b4f44`, and an independently mirrored copy agrees, but the canonical SourceHut ref remains unverified. Keep that matrix ref open; do not count the mirror as canonical proof.

## Changed-head and WAFRN reconciliation (2026-10-24)

The seven refs listed as advanced in the canonical current-head follow-up were freshly queried against their upstream default branches; each returned the same SHA recorded there:

- Bonfire `72e45a2c5e8602558b2d807479b7a34fd401e999` (changelog-only)
- BookWyrm `3277c68e76d4c5a14ae94b2bd55bab8faa7ba784` (Pillow dependency bump)
- Discourse `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d` (notification filter availability UX)
- Forgejo `97c11f050875e04329a0abcac5ef70cf31e2d7c2` (commit-status empty-input guard)
- Lemmy `9b9e1dfad183994a814ab6bf4cc2d2badc7b057a` (dependency/API compatibility batch)
- Misskey `61faa2dbcc29dd81f4892178c222a66bc837d089` (changelog template only)
- Fedify `4648c04e91cb2911fb5dc740c887476d11db6f9c` (2.4.5 release series)

The Discourse change is retained as a non-implemented UX candidate: correctly hiding a notification category requires a complete per-user history summary and live updates, not a heuristic over the current page. Forgejo's guard is for repository commit-status input; no matching local owner/path was established. The remaining changes above are changelog, dependency, or stack-specific and yielded no direct product patch in this pass.

WAFRN `main` currently resolves to `eb538e20402244b9335f6548369cb658d8beb9da`, matching the dedicated current-head review receipt. The receipt finds no behavior gap in its poll, inaccessible-parent thread, search-index, or scheduling changes. The sourcehut canonical `v2` ref remains the sole uncorroborated row: the official endpoint returned HTTP 418 and no browser surface is available. The mirror's `9c8693ea555d6363c8e56798df640489fa6b4f44` remains corroboration, not canonical proof.

Fourteen of 53 refs have now been directly re-queried during this continuation (the seven moved refs, WAFRN, and six unchanged refs). The earlier snapshot follow-up reports 52/53 current-head corroboration; do not treat this 14-ref refresh as completing the full SHA-to-head audit.
