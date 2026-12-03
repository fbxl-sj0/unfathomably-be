# Funkwhale playback and recent-commit follow-up, 2026-10-01

## Evidence and scope

The official GitLab project 17 API returned seven `develop` commits after
2026-09-22T13:59:07Z and before 2026-10-01T00:00:00Z. The four non-translation
patches were read: input overflow fade `6a7835ff`, Docker nginx S3 resolution
`38d3679a`, about-page presentation `3d2c8aa8`, and mixed-button radii
`64dde65a`. These target Funkwhale's Vue components or Docker nginx, not an
equivalent React/Caddy implementation. The other three commits were confirmed
to change only Persian or Lithuanian locale files, with complete API diffs
retained. They have no application-behavior adaptation in this batch.

The previously open playback finding comes from September 11 commit
[`5e11bfda`](https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/5e11bfda).
The earlier note incorrectly linked it to September 17's library-privacy
patch `63aa54cf`; that attribution is corrected. This older finding remains
relevant unfinished work, not a new commit in the frozen delta window.

## Local adaptation

- Preserve up to six distinct audio alternatives from accepted Audio links and
  public Funkwhale track metadata. Keep legacy `media_url` and `media_type`.
- Support the track-level `listen_url` when uploads were not prefetched.
- Accept relative or absolute provider-origin listen URLs without silently
  following protocol-relative or cross-authority references.
- Add `to=mp3` only for the approved Funkwhale provider's versioned listen API,
  never for arbitrary generic audio files. Merely browsing does not request
  audio or trigger a transcode.
- Pass browser playback through the existing media-proxy policy when enabled.
- Retain alternatives in the FE queue, advance after a failed source, stop
  after the bounded list, and expose source opening and an explicit retry.
  Aborted loads do not start another remote attempt. Older single-source APIs
  remain usable.

## Qualification status

- BE: 20 focused tests passed, warnings-as-errors compilation and changed-file
  formatting passed. Strict affected-source Credo has 37 baseline findings
  versus 35 current, with zero new findings; whole-repository lint is not being
  claimed clean.
- FE: 20 focused tests, full TypeScript checking, affected-file ESLint, i18n
  consistency, and the production build passed under Node 26.3.1.
- Native Brave playback: one failed source fell back to a decoded WAV; a lone
  failed source stopped until explicit retry caused a fresh request. There
  were zero unexpected browser errors. Three intentional fixture 404s were
  observed, not hidden. No production user activities were created.
- Deployment and artifact identities are recorded in the continuity ledger
  after execution. This focused playback check is not a full page-soak audit.

The larger 53-source matrix audit remains active. This document does not
advance its global completion boundary.

<!-- end of UPSTREAM_MATRIX_AUDIO_2026-10-01.md -->
