# Manyfold model-file authorization comparison

Review date: 2026-10-21

## Upstream finding

Manyfold advisory GHSA-v8pw-3r2f-3fqm / CVE-2026-28225 reports that model-file
operations loaded a parent model without applying the caller's policy scope,
and that conversion accepted a file ID without confirming its authorization.
The issue allowed cross-library file access and modification.

Source: [Manyfold security advisory](https://github.com/manyfold3d/manyfold/security/advisories/GHSA-v8pw-3r2f-3fqm)

## Local comparison

Unfathomably does not expose Manyfold's model-library or file-conversion
controller. Its closest object-ID surface is `/api/v1/media/:id`. Media reads
use `Object.authorize_access/2`, which retains public access for actorless
legacy objects. Reusing that helper for writes was too permissive: any account
with `write:media` could change the `name` field of an actorless object by ID.

Media updates now require an explicit actor matching the authenticated account
and an ActivityStreams media type (`Document`, `Image`, `Audio`, or `Video`).
Regressions cover non-owner updates, actorless legacy objects, and non-media
object IDs; denied requests must leave the stored description unchanged. Public
media delivery remains governed by ActivityPub object visibility and is not
treated as a private library-file endpoint.

## Qualification

The regressions have not been run. The Windows BE test toolchain stops during
native dependency compilation before test assertions, and the available Midcom
Linux runner timed out during SSH connection. No production deployment was
made.
