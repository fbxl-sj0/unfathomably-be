# Public-origin federation QA

Some stock peers refuse every private destination, even for explicitly allowed
development hosts. Test those peers through operator-owned public DNS names and
a real HTTPS gateway. Do not borrow public IP ranges or disable the peer's fetch
policy, signature checks or TLS verification.

The pair harness separates these settings:

- `SMOKE_A_HOST` and `SMOKE_B_HOST` are private Docker aliases.
- `SMOKE_A_ORIGIN` and `SMOKE_B_ORIGIN` are advertised actor origins. Defaults
  preserve the private HTTP fixture behavior.
- `SMOKE_BIND_ADDRESS` defaults to `127.0.0.1`. An explicit RFC1918 interface
  adds a binding for a separately managed QA gateway while preserving the
  loopback binding used by the harness's local API probes.
- `SMOKE_A_PORT` and `SMOKE_B_PORT` select the host-side ports; the application
  still listens on port 4000 inside each container.

For example, an HTTPS gateway for two operator-owned names can forward to the
QA host's ports 4831 and 4832. Run the pair or Discourse lane with:

```sh
SMOKE_A_ORIGIN=https://matrix-a.example.org \
SMOKE_B_ORIGIN=https://matrix-b.example.org \
SMOKE_BIND_ADDRESS=192.168.1.20 \
SMOKE_A_PORT=4831 SMOKE_B_PORT=4832 \
bash build_scripts/two-instance-federation-smoke.sh
```

Use real public DNS and valid certificates for those names. Restrict gateway
access to the QA operator's network and egress addresses. Do not add the public
names as Docker aliases or host-file overrides: that makes stock peers resolve
them back to private addresses and defeats the purpose of the fixture.

Check an existing ATProto handle or other virtual host before reserving a name.
Deploy exact-host routes without changing production social routes. Retain one
small configuration rollback copy and remove only the QA routes when retiring
the gateway. This harness does not deploy or manage a public gateway itself.

For account-family lanes such as Wafrn, the actor hostname is already separate
from the application container. Set `BE_HOST` to the public hostname and
`BE_PROXY_ALIAS` to a different private Docker name, alongside the explicit
`SMOKE_BIND_ADDRESS` and gateway-facing `BE_PORT`. The default proxy alias
continues to match `BE_HOST` when this opt-in is absent. Wafrn already advertises
HTTPS on port 443; its private stock peer still uses the fixture CA as before.

Qualification remains the complete bidirectional lane. A successful actor GET
or a resumed diagnostic is not a full matrix pass.

## Unmodified PieFed lane

The PieFed lane requires three distinct public HTTPS origins on port 443:
`SMOKE_A_ORIGIN`, `SMOKE_B_ORIGIN` and `PIEFED_ORIGIN`. Keep `SMOKE_A_HOST`,
`SMOKE_B_HOST` and `PIEFED_PROXY_ALIAS` as separate private Docker aliases.
The peer proxy retains its loopback API binding and adds the explicit
`SMOKE_BIND_ADDRESS` interface for the separately managed HTTPS gateway.
Forward the third hostname to `PIEFED_PORT`, alongside the two backend ports.

Set `PIEFED_SMOKE_VALIDATE_ORIGINS=1` to check this origin configuration without
creating fixtures or invoking Docker. This checks syntax and separation only;
verify real DNS, certificates and gateway routing separately. Before startup,
provide the verified `PIEFED_SOURCE_ARCHIVE`, `PIEFED_SOURCE_REVISION` and
`PIEFED_ARCHIVE_SHA256`. The lane builds the upstream Dockerfile unchanged and
requires the `stock-https-v1` image provenance profile. The historical
`private-http-v2` source-rewrite image is not valid stock-peer evidence.

<!-- end of README-public-origin-qa.md -->
