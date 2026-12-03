# Owned public federation companions

Public discovery alone cannot exercise an authenticated peer's reverse actions.
Use a controlled, unmodified public stock fixture for those actions. Keep
third-party instance probes separate; their operators have not consented to
automated reverse posting merely because their actor is discoverable.

The first qualified companion producer is PeerTube. Other platforms still fail
closed until their own native workflows produce equivalent evidence. This is
not an option to turn off reverse-direction checks or browser qualification.

## Produce evidence

Run the complete PeerTube harness with `PEERTUBE_PUBLIC_ORIGINS=1`,
`PEERTUBE_RUN_PUBLIC_AUDIT=1`, distinct real HTTPS origins, and a digest-pinned
official PeerTube image. Set `FEDERATION_SMOKE_CANDIDATE_SHA256` to the immutable
candidate identity recorded by the runner. It must describe the actually
mounted runtime sources, including any qualified overlays, not just a version
number or the smoke script itself.

The supervising runner must record `candidate_sha256`, the same `peer_image`,
`exit: 0`, `stop_reason: null`, and an empty `source_drift` list after the full
process exits. Preserve failure receipts; never rewrite them into successes.

After the complete native run succeeds, create a new evidence directory:

```bash
python3 build_scripts/unfathomably_public_companion.py prepare \
  --directory "$EVIDENCE_DIR" --platform peertube \
  --base-url "$BE_ORIGIN" --identifier "$CHANNEL_ACTOR" \
  --candidate-sha256 "$CANDIDATE_SHA256" \
  --audit "$RUN_DIR/fixture/public-peertube.json" \
  --native "$RUN_DIR/lane.log" --run "$RUN_DIR/result.json"
```

The producer validates every required capability, all native lifecycle
dimensions, successful public audit actions, measured browser streaming, zero
browser error counters, verified public TLS, the immutable official image,
and exact backend/actor/candidate bindings. Only the three inherent PeerTube
text-community/moderation limitations may be recorded as unsupported. A missing
or failing capability cannot be relabelled to obtain acceptance.

Copies are bounded to 16 MiB per file. Existing evidence directories are not
overwritten. No OAuth tokens are needed for preparing or replaying receipts.

## Feed the strict matrix

```bash
FEDERATION_WIDE_PUBLIC_EVIDENCE_DIR="$EVIDENCE_DIR" \
FEDERATION_WIDE_CANDIDATE_SHA256="$CANDIDATE_SHA256" \
FEDERATION_WIDE_PEERTUBE_IDENTIFIER="$CHANNEL_ACTOR" \
bash build_scripts/unfathomably-wide-federation-smoke.sh \
  --public-only --no-safety --platforms peertube --public-replies \
  --base-url "$BE_ORIGIN" --report-dir "$NEW_REPORT_DIR"
```

Replay does not contact peers or create new follows, replies or reactions.
Validation rechecks the raw evidence and file digests. A failed public audit
check is never overridden by companion evidence. Native unfollow evidence is
labelled separately from an auditor preserving an existing relationship.

Acceptance applies only to the explicitly selected owned actor and candidate.
It proves neither reverse actions against an unrelated third-party instance
nor that a different candidate has passed. The shared safety contract and
other matrix lanes remain separate requirements.

<!-- end of README-public-companion.md -->
