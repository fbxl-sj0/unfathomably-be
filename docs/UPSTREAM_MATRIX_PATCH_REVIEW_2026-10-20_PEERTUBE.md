# PeerTube matrix patch review - 2026-10-20

## Source window

Official repository: `Chocobozzz/PeerTube`, branch `develop`.
The official commits API returned 32 commits with committer timestamps from
2026-10-13 00:00 UTC onward. The newest observed commit in that response was
`1e499b13d1ef16d1be2b2707b3e09f750764c43f` at 2026-10-16 15:06:50 UTC.
The timestamp filter uses committer time, not author time.

## Subject screen

Thirteen commits are translation-only:

- `1e499b13d1ef16d1be2b2707b3e09f750764c43f`
- `5805fac6f9dafed79d40e97491fb4bd1d61aa971`
- `cc1ed9657143edf3c71c94817791fe91cfc6ff4e`
- `c7938721989327e66ebba541ed657ca75868e8e2`
- `7f1c6b818098b59e3435e45f633fbc3209eec730`
- `7a06b18a50dc0886ed05313a62745f6908b64d15`
- `44bc73828d31e26ff71555b0faf865d01d5371f6`
- `02310f5a30f51518b86f27938379e09ba3678d24`
- `5579ff28ddd890069bcf414e040dad679e355fd6`
- `4b057c30a77c3de9bd1ae87155d6fefc3ae0f891`
- `ed9577d92090a29caa6da0ef5e275d4f96a763dd`
- `6a2323a4b70debbe5a057fdb6c2bc951f3ffcd80`
- `2b3d3ae2082bbf512129732799b602be86932a55`

The other 19 subjects include UI/content preferences, video and comment-feed
filters, playlists, channel synchronization, RTMP cleanup, database replicas,
LDAP two-factor authentication, plugin user deletion, storage behavior,
audit-log settings, dependencies, documentation, and media presentation.
Fifteen of these 19 remain at subject-only or partial review.

## Patch-level comparisons

- `8788b1ad5a1409871bd26224f741b737165dc809` patches PeerTube's vendored
  `node-media-server` to clean up RTMP stream state when clients use stream ID
  zero, reject reentrant play/publish operations before overwriting session
  state, and guard missing publisher/player sessions. Unfathomably has no
  matching RTMP ingest/session subsystem, so this is not a safe code port.
- `a17b7698d9b95f656e6f846438def9e85b117a65` adds playlist-backed PeerTube
  custom markup and rejects incompatible markup attributes. No local playlist
  integration was established in this review; this remains a product/workflow
  comparison, not a direct patch.
- `f9d1dc33189d654e898d9dc7794e0d644e6165bf` adds an `onLocalVideo` boolean to
  PeerTube's comment-feed API and tests both local and remote filtering. Its
  feed/object contract differs from Unfathomably's status and source APIs; no
  direct port was selected.
- `129b14a816b026b7ebc195fed5ac37367f256234` enables two-factor operations
  for LDAP users by validating the directory credential, adds tests for the
  LDAP login challenge and two-factor enable/disable flows, and applies a
  fail-closed per-user rate limit to current-password checks. Unfathomably
  already routes password confirmation through its authenticator abstraction;
  LDAP confirmation uses the directory authenticator and has directory-only
  password coverage. The per-target rate-limit equivalence was not established
  here and remains open rather than being assumed present or absent.

## Remaining work and disposition

- Window count: 32 commits; 13 translation-only; 19 other changes.
- Patch-level comparisons: four commits; three have a clear non-port disposition,
  while the LDAP two-factor review retains an open rate-limit subfinding.
- Fifteen non-translation commits remain at subject-only/partial review.
- Detail for channel-sync retry-order commit
  `327f6697305026cd7afacb3e50075f2074fa46f8` was unavailable: the official
  commit-detail API returned HTTP 422 and the public commit page returned 404.
  It remains explicitly unreviewed at patch level.
- No product source change or deployment is selected from this bounded pass.

Primary sources:

- [PeerTube commit history](https://github.com/Chocobozzz/PeerTube/commits/develop)
- [RTMP stream cleanup commit](https://github.com/Chocobozzz/PeerTube/commit/8788b1ad5a1409871bd26224f741b737165dc809)
- [Playlist markup commit](https://github.com/Chocobozzz/PeerTube/commit/a17b7698d9b95f656e6f846438def9e85b117a65)
- [Local-video comments feed commit](https://github.com/Chocobozzz/PeerTube/commit/f9d1dc33189d654e898d9dc7794e0d644e6165bf)
- [LDAP two-factor commit](https://github.com/Chocobozzz/PeerTube/commit/129b14a816b026b7ebc195fed5ac37367f256234)

## Correction: channel-sync commit detail and current review count

The prior statement that commit details for 327f6697305026cd7afacb3e50075f2074fa46f8 were unavailable was incorrect. My request omitted the f after 327; the corrected official API request succeeded. Do not treat the earlier 422/404 as an upstream access problem.

The commit carries a fromChannelImport marker across retries and retains the source video publication timestamp when a delayed import is published. Its regression test fails the first item in an external channel import, retries it, and asserts that the final channel order still matches the upstream order. This is a patch-level source review; comparison against local inbound ActivityPub and remote-source retry semantics remains pending.

Commit 4b6777c83d8e147c5474e7fce4fe19b1d1fe29c8 was also inspected. It makes PeerTube video redundancy timeout configurable and uses that distinct timeout for active mirror downloads and orphan cleanup, rather than reusing the video-import timeout. The local media-replica cleanup/transfer boundary remains to be compared.

Updated PeerTube accounting: 32 commits in the committer-time window, 13 translation-only, 19 other changes, six non-translation patch diffs inspected, and 13 still subject-only or partial. No product patch is selected yet.

## Continuation audit: 2026-10-20

- Reconciled the seven-day PeerTube `develop` slice using committer timestamps from 2026-10-13 onward: 32 commit rows, 13 translation-only rows, and 19 substantive code/UI/docs/operations rows.
- Disposition count: 16 of 19 substantive changes reviewed sufficiently for a decision; 3 are partial and remain queued: `172d446` (per-user video content preferences), `341818e` (stereo-3D transcoding/test matrix), and `e911c75` (audit-log toggle plus channel-card sorting and associated tests).
- Reviewed `6acc565` local plugin-path update: pnpm's cached local-directory reinstall behavior; no direct analogue in our Elixir BE or Soapbox FE, so no port.
- No direct source change is justified by this PeerTube slice so far. In particular, don't port PeerTube-specific FFmpeg transcode semantics or an optional audit-log disable switch into our different media and accountability models.
- Keep the per-user content-preference idea as a Worlds UX candidate, not an approved port: PeerTube's categories/languages/live-VOD fields have no demonstrated one-to-one mapping in our federated object model yet.
- Next: finish the three partial diffs, then continue with another source-backed matrix repository. Owncast remains closed at v0.3.0 and is not a target without new commits.
## Final disposition correction, 2026-10-20

- The three previously partial PeerTube changes were examined sufficiently to make a decision. The seven-day PeerTube substantive slice is now 19/19 dispositioned; 13 translation-only rows were screened by commit type and were not patch-reviewed.
- `172d446` persists per-user video category/language/live preferences through validation, APIs, and import/export. Keep as a Worlds UX candidate; do not port PeerTube category/live fields without an object-model mapping.
- `341818e` preserves declared stereo-3D packing through PeerTube's FFmpeg transcoding profiles. Not applicable to our current media pipeline, which does not perform the same video transcoding.
- `e911c75` contains opt-out audit logging (default enabled and endpoint returns forbidden when disabled), channel-card sorting, and test/object-storage adjustments. Do not add an audit-disable switch without a separate accountability/retention decision.
- There is no remaining unreviewed substantive commit in this PeerTube seven-day slice.