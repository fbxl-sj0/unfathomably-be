# Federation matrix patch review: Gancio (batch 64)

- Corrected the stale source mapping: Gancio's official development guide points
  to `https://framagit.org/les/gancio`, branch `main`. The earlier GitHub API
  404 was a wrong-host lookup, not evidence that the project had stopped moving.
- Enumerated 95 commit objects on `main` since 2026-10-01. Eight selected
  behavior patches received full patch review, two larger patches were only
  partially screened, and the remaining 85 were screened by commit metadata.
  This is not a claim that the 95-commit window is fully patch-reviewed.
- `537baeb29da48d1d30129f8528be79c00177afb2` limits destructive/edit controls
  for events imported from elsewhere and uses their original URL as canonical.
  That Gancio event-admin ownership model does not map to our remote status
  actions; no local patch was selected.
- `c16571d385950077a219ce724c8302a46d7314c7` accepts nullable/string Place
  coordinates and makes Place names optional. Our Place changeset casts numeric
  inputs to floats and enforces latitude/longitude ranges; event discovery also
  passes coordinates through a bounded normalizer. The interoperability
  behavior is already represented locally; no coercion broadening was added.
- `79765258b1bd7989a701944a6c8df2b283e2c74f` computes Gancio's application
  actor URL at request time instead of capturing it at module load. No matching
  import-time actor URL defect was established in Unfathomably, so this is not
  copied speculatively.
- `3ab1249d34c2fd54a30c0ddfce7b0fa509313315` adds staged retries to Gancio's
  in-memory `SIGN_AND_SEND` task. Our outbound ActivityPub deliveries use
  persistent Oban work; copying an in-memory retry list would weaken durability.
- `5f25d66d1d5f740bf0e2272fb0eaaa5b57f7bc4a` fixes Gancio's task-retention
  condition for a final retry. Its scheduler state is not equivalent to Oban's
  persisted job states, so no direct implementation was selected.
- `3ac882881a94b13d8e762b5c4905bb16e72fc55a` supplies empty defaults for
  optional RSS template arrays. Local feed handling is maintained separately;
  this comparison does not reopen or claim a new RSS defect.
- `f1ab546a407c047d8a6878a6550d04e46c35f720` includes settings timestamps in
  Gancio's event-list cache validator. A matching local event-list cache path
  was not established in this slice; retain this as a separate cache audit item.
- `f64fb9176f90699cf6d660c2690f0b3bb2be35f9` adds a first-Zod-error helper,
  which has no direct equivalent in the local Elixir validation path.
- The large private event-metadata feature (`ea03156de13a74bbb8cb77c5ffa9e343a98ecc20`)
  and plugin-setting validation change (`7fcc1713cb8ef96cc6fba714459a41817a4ee7ce`)
  were only partially screened because their diffs exceed this batch's bounded
  review. Neither is closed or ported; both remain candidates for a separate
  full review. Private plugin metadata must not be copied into federated object
  payloads.
- No BE runtime source change was selected. No tests or deployment are claimed.
