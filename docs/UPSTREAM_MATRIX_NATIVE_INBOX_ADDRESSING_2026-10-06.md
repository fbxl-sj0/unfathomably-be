# Native inbox addressing and Image updates

## Scope and evidence

This checkpoint compares ten more complete federation, routing, sharing and
test blocks from Wanderer commit
`a93566bcd055e5a0a2c2a849cad2f6544fb8f579`.
The frozen primary SHA-256 is
`15184250cfa11bfc0fe27f319cfa17cf9b152cec9f34ace0aa32da8c81d0efdb`.
Explicit coverage is 33 of 305 blocks. The remaining 272 blocks and the
aggregate commit itself are not declared reviewed or closed.

## Object audience versus delivery hints

Stock Wanderer puts a public Trail's recipients on the outer activity while
omitting the embedded object's audience. An addressed inbox also needs to
retain its local recipient for delivery. Those transport details must not be
allowed to change an explicitly private object into a public one.

- `CreateGenericValidator` inherits public recipients only when every object
  addressing field is absent, null or an empty list. Any nonempty `to`, `cc`,
  `bto`, `bcc` or `audience` remains authoritative.
- Producer delivery collections use exact actor or same-host context paths,
  not any URL on the same hostname ending in `/followers` or `/members`.
  A cached actor's advertised follower collection remains valid even with an
  opaque path or a separate collection host.
- `Utils.maybe_splice_recipient/2` performs eligible inheritance before adding
  the local inbox hint. Public object recipients remain unchanged. For a
  private object, the existing object `cc` survives; the public envelope's
  `cc` is not copied into it.
- Embedded actor references are normalized through the existing bounded
  ActivityPub identifier helper. No extra network lookup is introduced.

The established Wanderer extension regression now exercises actual inbox
preparation for Create and both Update variants instead of manufacturing an
already-spliced object.

## Standard Image update parity

Create accepted standard Image objects, but the standard Update validator,
known-object fetch selector and shared updatable type set omitted Image.
Accepting an Update without applying its local effects could therefore leave
the original photograph and content in place.

Image now follows the existing standard validation and update path. Tests
prove both a persisted authorized content/attachment edit and rejection of
an edit from another actor on the same host. Existing ownership checks and
the normal serialized object updater remain in control.

## Scoped qualification

- 69 required cases passed across three exact test files, with no skips.
- 37 cases are new: 35 audience/delivery cases and two real Image update cases.
- 16 established native-extension cases and 16 PostgreSQL discovery visibility
  cases passed again.
- All six changed owners passed formatting checks and the backend compiled
  with warnings treated as errors.
- Tests ran in the reused network-isolated QA tree against its private
  PostgreSQL database at `127.0.0.1:55432`, which was stopped afterward.

The first run passed 67 of 69 cases. It exposed the real missing Image
side-effect type and an Announce fixture running with federation disabled.
After correcting those, the remaining fixture failure demonstrated the
canonical remote Update fetch required by the existing authority check.
The fixture now supplies that exact origin response; the security check was
not bypassed, and unexpected HTTP requests are not accepted by a blanket mock.

## Resource discipline and remaining work

The final overlay is 32,067 bytes and the final compressed result is 32,677
bytes. Existing source, dependencies, build artifacts and private PostgreSQL
were reused. No new full clone, full backup or build tree was created, and no
user backup or production content was deleted. Qualification uses two BEAM
schedulers and refuses to start with less than 5 GiB free on the QA volume.
Future overlay helpers now compare file bytes before installing them, avoiding
unnecessary writes and timestamp changes to unchanged owners. That helper
refinement is not claimed as part of the already-executed test run.

This is not full release, matrix, browser, migration or cross-node
qualification, and it is not a deployment. Continue the retained private-share
immutability, withdrawal-recipient, UTC filtering and authority-bound degraded
cache comparisons. Consolidated release gates and rolling HA deployment are
still required before claiming the accumulated changes are live.

<!-- end of UPSTREAM_MATRIX_NATIVE_INBOX_ADDRESSING_2026-10-06.md -->
