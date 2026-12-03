# Pixelfed patch review: 2026-10-20

This receipt records three exact Pixelfed commits reviewed for behavior that
could improve Unfathomably. It is a patch-level disposition, not a claim that
the Pixelfed matrix lane or all commits in its current window are complete.

## `5a3b6345635fc7812a89395683d23368c22c6e83`

Pixelfed requires the actor URL in a signed inbox activity to match the remote
account owning the signing key. This closes same-host impersonation, where a
valid key belonging to one account is used to claim another account on that
same server.

Unfathomably already enforces this in
`Pleroma.Web.Plugs.MappedSignatureToIdentityPlug`: it uses the verified signer
identity and compares it with the payload actor through
`Pleroma.Helpers.UriHelper.equivalent?/2`. The comparison normalizes scheme and
host case and default ports, but still compares the complete path, query, and
fragment. A regression case now explicitly rejects Alice's key claiming
Mallory's actor URL on the same host.

Disposition: already protected; added focused regression coverage. No runtime
behavior change.

## `949ce8310af8abcebc0b8232f34df2d09711d914`

Pixelfed counts each attempted Undo-Follow delivery against a per-run cap,
including deliveries that fail. The inspected BE has no Pixelfed-style
followers-synchronization collection consumer or equivalent bulk Undo loop.
Our ordinary Follow/Undo activity handling is a different path, so changing it
to emulate this loop would add behavior without an applicable caller.

Disposition: no port; no equivalent loop found in the reviewed subsystem.

## `961997b2098dc7e51428809fc62fda25dddde689`

Pixelfed marks missing source files on image-optimization jobs so its hourly
catch-up command does not enqueue the same unusable media row forever. The BE
has no corresponding image-optimization workers, `skip_optimize` state, or
media-optimization catch-up command. The targeted source search found only
local-storage migration/store references, not an analogous job loop.

Disposition: no direct port; this patch addresses a Pixelfed-specific worker
loop absent from the reviewed BE architecture. This does not claim that every
stored-media reference is healthy.

## Qualification limit

The new regression test was not run in this Windows environment. The previously
observed backend test compile blocker is the `majic` native dependency's
POSIX-only `arpa/inet.h` include. The test therefore records intended coverage,
not a passing runtime receipt.
