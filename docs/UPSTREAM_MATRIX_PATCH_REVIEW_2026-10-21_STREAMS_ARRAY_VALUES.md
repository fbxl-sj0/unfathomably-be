# Streams Current-Head Review, 2026-10-21

Scope: exact release and development head patches from the current matrix
snapshot. This receipt records these two branch refs only and does not close
the full Streams lane.

## Release ref

- SHA: `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`
- Patch: `group issue`, followed by version metadata `26.8.14`.
- The functional change stops HTML-escaping every string during generic
  ActivityPub object storage and re-encapsulates the decoded JSON value. This
  relies on Streams' `ASObjectStorage` path and has no direct one-to-one BE
  function; do not transplant a broad string-escaping change without a separate
  storage/rendering security review.

## Development ref

- SHA: `d7cf0472b7fef9052600d6f20ed8822c2dc51735`
- Change: accept array-valued ActivityStreams verbs and select an object when
  the activity's `object` property is an array.
- BE already bounds and chooses concrete types through `Type.first_known/2`
  before dispatch, including nested object type arrays. The existing
  `native_type_array_test.exs` covers ordering, specialized types, IRI types,
  tombstones, and malformed members.
- Added lossless singleton-array normalization at `ObjectValidator.validate/2`.
  Multi-object arrays remain untouched to avoid silently dropping additional
  targets; the Announce validator regression case covers the scalar-equivalent
  singleton form. The test has not been run in this pass.
- W3C ActivityStreams guidance permits multiple values for non-functional
  properties and recommends consumers process all values or choose one. This
  narrow normalization follows that guidance without changing multi-value
  semantics.

## State

- Source and regression test are implemented but unqualified.
- No build, test, lint, source synchronization, or deployment was performed.
- Streams release and development refs remain separately tracked; the full
  matrix and historical audit remain open.
