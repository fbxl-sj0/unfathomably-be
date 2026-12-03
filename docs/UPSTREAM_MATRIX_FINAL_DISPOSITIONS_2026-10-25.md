# Final dispositions for the 206-candidate cohort

Date: 2026-10-25

This review reconciles the current ledger after the user-selected 1,405
dispositioned / 7 open owner-selector checkpoint. That checkpoint remains a
historical baseline. The later audit status recorded 1,408 / 4 overall and
202 / 4 in the original 206-candidate cohort. It listed four remaining rows,
but its Gancio entry is stale: the current ledger already has a closed
disposition backed by the row-288 receipt. This review accounts for that
earlier closure before finalizing the other three rows.

## Gancio 28181f0c8198848262158e405a87d9ff37de2fa7

Disposition: `native_bounded_integrity_proof_safe_noport_closed`.

The existing row-288 review closes this exact comparison. It rejects the
upstream ordering that performs remote proof-key resolution before HTTP
signature admission and the logging of raw proof/signature material. The
receipt is `UPSTREAM_MATRIX_LEGACY_ROW288_GANCIO_PROOF_2026-10-24.md`, SHA-256
`6a9d0d1afa8cf40bea7f4142a16d3901a50e27a40618817c7d877ef26f5b98ed`.

## Mobilizon 1bf5107a027066fddb4117c60fd5850c643ae2fb

Disposition: `tz_world_update_backend_alignment_fixed_qualified_closed`.

The canonical backend selects `TzWorld.Backend.SpatialIndex` with locked
`tz_world` 2.5.0. The timezone review records 214 affected tests passing,
including seven new cases, and real 2026d data checks for Toronto, Paris,
Sydney, and Tokyo. Both live nodes currently have the same timezone-data
payload at the dependency path, SHA-256
`69b6c83bb5f51d2a928932efa32c67119ec7da03518cc152794e368dc3633ef2`.
This closes the candidate comparison; it does not replace the deployment
check that the payload survives the dependency build.

Evidence: `UPSTREAM_MATRIX_TIMEZONE_2026-10-02.md`.

## Mobilizon b00757c22341e829270de39673cc4df52e7b1c20

Disposition: `no_port_remote_media_proxy_architecture_closed`.

The upstream retry change belongs to a dedicated background media downloader.
Unfathomably routes remote media through its media-proxy architecture and has
no matching downloader whose retry contract could be changed. The upstream
policy therefore does not transfer safely.

Evidence: `UPSTREAM_MATRIX_PEER_MEDIA_2026-10-02.md`.

## Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f

Disposition: `native_block_sync_private_review_deferred_default_off_closed`.

The comparison is dispositioned as a deferral. Keep the private BlockSync code
default-off and unadvertised. Private native and stock-peer tests cover signed
snapshots, authenticated inbox handling, lifecycle repair, and dropped-delivery
recovery. The remaining gates are canonical fault-harness integration,
unknown-source convergence, broader network and SQL interleavings, safe
migration handoff, and rolling HA delivery. This is not a claim that BlockSync
is release-qualified or enabled in production.

Evidence: `BLOCK_SYNCHRONIZATION_IMPLEMENTATION.md` and the row's existing
Pixelfed review history in the matrix ledger.

## Accounting and release boundary

The current global ledger is 1,412 / 0, and the original cohort is 206 / 0.
Relative to the stale 1,408 / 4 audit checkpoint, Gancio was already closed by
its existing receipt; the other three rows are finalized here. The selected
1,405 / 7 checkpoint is preserved as history; its six already-resolved rows
were not reviewed again. The final Pixelfed row is counted as dispositioned
because the release deferral is explicit, while its feature and release gates
remain open.

No production database or application files changed during this ledger review.
Full BE and FE release qualification and the social-b then social-a rollout
remain separate gates.

<!-- end of UPSTREAM_MATRIX_FINAL_DISPOSITIONS_2026-10-25.md -->
