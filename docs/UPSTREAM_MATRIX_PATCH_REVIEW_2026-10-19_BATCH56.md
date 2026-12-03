# Upstream matrix patch review, batch 56

## Nostr NIP-01 empty filter lists

- Reviewed `nostr-protocol/nips` commit
  `37db639582d857e12468dcccd99b2c7f1d657da9` (2026-10-19). It clarifies
  that an explicitly empty selector array (`ids`, `authors`, `kinds`, or a tag
  selector) cannot match any event and must not be treated as an absent field.
- Canonical BE already preserves that rule in both directions. The relay
  protocol matcher returns no match for each empty selector; the client relay
  connection drops the entire unsatisfiable filter rather than broadening it,
  and rejects a one-shot request when no filters remain. Existing regression
  cases cover empty `ids`, `authors`, `kinds`, and `#t` filters.
- No runtime patch or changelog entry is needed. The focused existing tests
  were inspected but not run in this pass.

## Dokieli annotation store and index

- Reviewed `dokieli/dokieli` commit
  `66083423702f0b0c05f3eb9d96bf7b061e7d11aa` (2026-10-18), including its
  complete patch. It makes annotation visibility explicit, keeps Solid
  TypeIndex registrations separate for public and private stores, creates
  settings documents conditionally, serializes index writes per visibility,
  and offers bounded scans to discover entries missing from an index.
- The privacy and consistency lessons are useful, but this is a Solid WebID,
  WAC, RDF-container, and Web Annotation workflow. Canonical BE/FE currently
  have no corresponding native annotation store or target-index workflow. A
  TypeIndex-only port would not provide creation, audience enforcement,
  delivery, or useful UI, so no runtime patch is selected. The larger native
  annotation/publication workflow remains the separate item recorded in
  `UPSTREAM_MATRIX_NATIVE_PASS_QUEUE_2026-10-02.md`.
- No product changelog entry or FE change is applicable to this source-review
  disposition. Local code was not modified for these two commits.

## Iceshrimp JS source-access boundary

- Retried the official Forgejo patch and API URLs for
  `feee759dc4e8b54c96917a82da654589f490c5cb` (the `secureMode` commit). Both
  redirected to the instance sign-in page. Its commit title is not sufficient
  evidence to assess or port security behavior; this SHA remains unreviewed.

## Qualification boundary

- The NIP filter behavior already has focused unit-test coverage, but those
  tests were not run in this pass.
- The Dokieli and Iceshrimp commits did not produce local runtime changes.
- Matrix source-head and patch-review totals remain unreconciled across
  overlapping historical batches; this note does not advance a global count.
