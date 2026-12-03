# Upstream matrix patch review, 2026-10-19, batch 59

## Misskey current-head window

Repository: misskey-dev/misskey

Observed head: 70ac647faa6e131ed75bc54183c63914fc69d7e6 (2026-10-17).
The 2026-10-12 through 2026-10-19 window contained 14 commits. All 14 were
screened by subject and changed files. Behavior candidates were checked against
the local implementation; no runtime change was selected in this batch.

| Commit | Finding and disposition |
| --- | --- |
| 70ac647faa6e131ed75bc54183c63914fc69d7e6 | Dependency refresh only. |
| 6deef71938573db9f3747ad67fc44fbd83865586 | Reworks Misskey custom-emoji ZIP export around its ZIP reader library. The reviewed writer validates relative entry names, rejects symlinks and non-regular input, streams entries serially, handles duplicate archive names, and closes or aborts resources explicitly. This is useful hardening, but its Node file-handle writer is not a direct port to Pleroma's archive path. A separate bounded review of writer-side guarantees in Pleroma.SafeZip remains open; inbound archive validation must not be mistaken for outbound ZIP-name validation. |
| ea2c3aedc70ac87db3720a58f990dfaf301de6d9 | Fixes layout of Misskey's initial setup dialog. No equivalent setup-flow change was identified for this federation audit. |
| 8e07cf085adf7009583d234a208e30436f020e26 | Docker dependency refresh only. |
| 9916f7350eff12e2a67bdd952c44370f3f9acfda | Corrects a password-column comment; no behavior change. |
| d43954b333045e6c5fbd7e1b47592088980d5912 | Updates mfm-js in package manifests and lockfile and adjusts one test mock. Unfathomably FE does not use Misskey's MFM renderer, so no dependency change was selected. |
| 19d30f044d3ac3bc24824678d24994c3d005fb96 | Security documentation only. |
| 4ae9364dfca718f0cc7b596711dcdd594528a39b | Translation updates only. |
| a99ddbc5fc678c90acf33a3899280ccbb3f08100 | Version metadata only. |
| d543d8b706b5fe36d277e5c427266cacfd6adf3b | Adds a Misskey-local clip column backed by Misskey's own saved-clip model; no interoperable ActivityPub equivalent exists in this client. |
| 9e3d8d11dbb23aa3cd0709f3d29a6a9df3107e16 | Blocks use of an emoji marked localOnly on remote notes/renotes. Unfathomably has no per-emoji localOnly field or API contract. Adding a blanket ban on local emoji reactions to remote posts would be broader than the source behavior and harm federation, so it was not added. |
| afe9db2694ba820ac1b93155881f39e35ffe01d1 | Adds persisted auto-archive jobs for announcements. Unfathomably already exposes announcement start/end times and filters announcements outside that window; this provides the user-visible expiry behavior without a separate active flag or per-announcement job. No duplicate scheduler was added. |
| 65332e55049aa2ae332d3c3e165e3bcf4e3c8bda | Dependency refresh only. |
| 77eb76af1d396cb0026bcbc088e705e7563c5ba9 | Moves duplicated MFM rendering code into a shared Vue helper used by Misskey's main and embedded frontends. This is a Vue/MFM-specific structure, not a portable change for the React Soapbox FE. |

## Mitra current-head window

Repository: silverpill/mitra, default branch main.

Observed head: 10c06f787a4ebe5574985d8c09c76fd3b0221941 (2026-10-16).
The window contained five commits:

| Commit | Finding and disposition |
| --- | --- |
| 10c06f787a4ebe5574985d8c09c76fd3b0221941 | Returns the NodeInfo software name mastodon specifically to Gitea/Forgejo user agents because Forgejo's validator rejects Mitra's real software name. This is a client allowlist workaround, not a protocol capability. Unfathomably will not misidentify itself as Mastodon; retain accurate NodeInfo identity and capability evidence. |
| 26330505a809f020fd45da0387791209ff43be4f | Adds an HTTP funding URL to project metadata. |
| eb41d2b84953890716b29125b865eab1074f4bd9 | Adds FUNDING.yaml; repository metadata only. |
| 8767de0a61b55fb31f3edb62a43c40e8e9259c67 | Removes a README directory link; documentation only. |
| 41abffc6f5fa11f1598026530d652f89e6d372c7 | Adds a full profile post-count recount migration and a diagnostic SQL query. Unfathomably already has User.update_note_count/1 and invokes it from local-state cleanup, so the portable self-repair lesson is already represented. Avoid a large one-time table recount without evidence of current counter drift. |

## Batch outcome

- Misskey: 14 commits screened; behavior patches reviewed for ZIP export,
  local-only emoji, clip columns, and announcement expiry. No duplicate
  runtime feature was added. The outbound SafeZip writer review remains an
  explicit follow-up and is not claimed complete here.
- Mitra: all 5 commits screened; both behavior changes reviewed at patch level.
  Existing note-count repair was confirmed; no new runtime change was selected.
- No BE or FE application source, tests, changelog, deployment, database, or
  migration control changed in this documentation batch. No tests or lint were
  run. The matrix audit remains in progress.

<!-- end of batch 59 -->
