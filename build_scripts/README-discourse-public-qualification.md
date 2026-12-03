# Owned public Discourse qualification

`DISCOURSE_PUBLIC_ORIGINS=1` selects an operator-owned public HTTPS fixture.
Provide `DISCOURSE_HOST`, `SMOKE_A_ORIGIN`, and `SMOKE_B_ORIGIN` with working
public DNS and normally trusted HTTPS edges. Backend origins must use port443
and must differ from their raw Docker aliases.

Forward each edge only to its owned QA listener. Discourse's management listener
remains loopback-bound by default. The public proxy supplies the configured Host
and HTTPS forwarding metadata; it does not generate certificates or alias public
names onto Docker addresses. The private fixture remains the default and retains
its short-lived, explicitly trusted QA CA.

Public mode rejects a custom backend CA bundle or nonempty Discourse internal-host
allowance. It enables native HTTPS URLs without changing ActivityPub signatures,
actor ownership checks, peer source, or delivery/retry behavior. Use the existing
source-archive checksum and revision controls to identify the stock peer.

The public-origin regression qualifies configuration and launch boundaries only.
It does not prove public reachability, bidirectional delivery, browser workflows,
or the full matrix. Those require actual owned-peer runs and separately bound
protocol, browser and native-action evidence. Never substitute private local
receipts or third-party read-only discovery for that public qualification.

<!-- end of README-discourse-public-qualification.md -->
