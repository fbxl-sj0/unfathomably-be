# Upstream matrix patch review: Forgejo experimental lane

Date: 2026-10-19

## Progress accounting

- Refreshed source heads: 26 of 52 behavior lanes; 26 remain.
- Forgejo is tracked as an experimental matrix lane. Its current `forgejo`
  branch head observed for this review is
  [`cf64767a1e4a9e209f9e885d55a2254ec3b7d481`](https://codeberg.org/forgejo/forgejo/commit/cf64767a1e4a9e209f9e885d55a2254ec3b7d481),
  dated 2026-10-19. The head change updates `swagger-ui-dist` and does not alter
  federation behavior.
- Patch-level reviews are distinct from screened commits and source-head
  refreshes. No Unfathomably code was changed in this batch.

## Relevant 2026 changes reviewed

- [`540551acf2eb847cb042aaa9ce6333b27cf7b6e9`](https://codeberg.org/forgejo/forgejo/commit/540551acf2eb847cb042aaa9ce6333b27cf7b6e9),
  SSRF protection: the ActivityPub HTTP client receives an expected-host set,
  constrains outbound connections through a host matcher, and blocks private
  and loopback destinations by default. The change specifically addresses
  signed-request `keyId` and actor identifiers pointing at unintended hosts.
- [`da8d5a8aef80f4caa10e3ad153881039817a8b78`](https://codeberg.org/forgejo/forgejo/commit/da8d5a8aef80f4caa10e3ad153881039817a8b78),
  redirects: the ActivityPub HTTP client rejects redirects, including for key
  fetches and mailbox delivery, rather than forwarding a signed request to a
  different destination.
- [`5c105c2e06d36fdf8cf23fcfc32289155a5e5991`](https://codeberg.org/forgejo/forgejo/commit/5c105c2e06d36fdf8cf23fcfc32289155a5e5991),
  host matching: comparisons now account for the serialized host including its
  port, avoiding a mismatch between normalized host names and non-default-port
  federation endpoints.
- [`81601eab85abdd4ada2ba0cfb33ef7eaaa8e225e`](https://codeberg.org/forgejo/forgejo/commit/81601eab85abdd4ada2ba0cfb33ef7eaaa8e225e),
  actor handles: remote Forgejo users use a `@name@host[:port]` identity form,
  with non-default ports preserved in the name and host representation.
- [`fd28fd896bbe7cd676618589ddf3f094906756e8`](https://codeberg.org/forgejo/forgejo/commit/fd28fd896bbe7cd676618589ddf3f094906756e8)
  adds following remote users and a feed view. It uses Forgejo's remote-user
  model and is not a reusable patch for Unfathomably's existing account-follow
  and timeline APIs.
- [`2fc3144de4cc157b4f6bd4c7f79724d51effd277`](https://codeberg.org/forgejo/forgejo/commit/2fc3144de4cc157b4f6bd4c7f79724d51effd277)
  updates the ActivityPub library and has no independently identified behavior
  to port from the reviewed diff.

## Local comparison and disposition

Existing Unfathomably defenses already reject private destinations in the
remote key-document and public HTTP-pool paths, and remote object fetches have a
response-size bound. Existing signature-document authority checks also cover
some key-document identity mismatches. These are meaningful controls, but they
do not establish that every ActivityPub signed request and fetch has the same
host-binding and redirect policy as Forgejo.

No blanket same-host restriction was copied. Unfathomably intentionally handles
separate key documents and multi-key actors, so the permitted relationship
between an actor ID, key ID, and fetched document must be defined without
breaking legitimate peers. The remaining security audit must verify that each
redirect hop is handled safely and that the final resolved address is checked
at connection time. It must also distinguish signed mailbox POSTs from
read-only document fetches; a policy that is correct for one is not
automatically correct for the other.

The port-aware identity change is a strong compatibility invariant: non-default
ports must remain part of remote actor identity and host matching. This pass
did not prove a local collision or loss of port information, so it is recorded
as a targeted regression-test candidate rather than a defect claim.

No code or changelog entry was made. Forgejo's remote-follow/feed feature is
specific to its federated repository-user model; its security changes provide
clear audit targets but not enough evidence to patch Unfathomably safely in
this batch.

## Next checks

1. Trace ActivityPub key-document and actor fetch redirect behavior separately
   from signed outbound delivery.
2. Verify host binding and DNS/address validation at the final connection
   boundary, including IPv4, IPv6, redirects, and non-default ports.
3. Add a regression test only after confirming the existing policy and
   compatibility contract for separate key documents.
