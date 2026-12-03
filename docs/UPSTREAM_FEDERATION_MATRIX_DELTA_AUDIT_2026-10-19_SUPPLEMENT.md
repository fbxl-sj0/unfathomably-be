# Federation matrix delta audit supplement, 2026-10-19

This supplement records source-head and patch-level review completed after the
October 18 reconciliation. It is an audit note, not a claim that all matrix
lanes or all commits have been reviewed.

## Coverage checkpoint

- Behavior matrix: 52 lanes.
- Source census: 53 rows, comprising 52 mapped repositories and one rejected
  FediGroups attribution candidate. FediGroups remains a hosted behavior-only
  lane and is excluded from the source-commit denominator.
- Current-head refresh: 25 of 52 repository heads. Twenty-seven heads still
  need refresh in this pass.
- This batch screened recent commit subjects for Pleroma, Streams, ActivityPods,
  Discourse ActivityPub, Bonfire ActivityPub, and Gancio. Hubzilla's current
  head had already been refreshed; two additional Hubzilla diffs were reviewed.
- Selected patch review is not full commit-history review. No full-matrix
  completion is claimed.

## Patch dispositions

- Streams `ed1345a0d16a9d5da208a80b9dcbe89cfd95663b` adds a `Collection`
  target classification when an Add target and the wrapped object's `context`
  resolve to the same URI after query/fragment removal. This is a narrow
  Conversation Containers helper, not complete FEP-171b support. Do not port
  it alone: safe support also needs owner authorization, access-filtered
  collection retrieval, and authentication of every embedded participant
  activity. An owner-signed Add must not become authority to forge another
  actor's Update. The FEP-fe34 origin model requires same-origin authentication,
  a valid integrity proof, or a fetch from the object's own origin.
- Streams `372e6bf16dab499964ddee7948b025c91d4e9c5b` was recovered from the
  official Codeberg diff and patch-reviewed in Batch 37. It adds the W3C Data
  Integrity v2 context to manually built outbound Follow and Accept messages;
  Streams subsequently signs such messages with its JCS EdDSA proof code. The
  local `DataIntegrityProof` component verifies inbound proofs but does not
  provide an outbound signer, so adding the context alone would not reproduce
  signed delivery. No source change was made.
- Hubzilla `1fbed78dee9223f2e6133b72740f8374790f6b10` excludes deleted
  location records while refreshing an actor address. This is sensible stale
  identity hygiene, but the Zot `hubloc` model has no direct local equivalent
  established in this review.
- Hubzilla `d6052cb12b261666b9f27aaa652704871e25a214` removes a secondary
  database ordering key from a feed query for performance. The query and
  storage engine assumptions do not map directly to the local Ecto/PostgreSQL
  path; no local query change is justified by this diff alone.
- Pleroma `9c76e0686a017ba465a5b61ce18447a04f517dc9` raises
  `pleroma_captcha` from 1.0.3 to 1.0.4. The canonical BE lockfile is already
  at 1.0.4, so this is already incorporated and needs no edit.
- Discourse ActivityPub `bfa925d4b0174223733c4c35aa62025dc4c48fb7` first
  allows the announcing actor's signature to authenticate an announced nested
  activity; `c4da09efac7a2335b2408fe98557bd26791c8278` narrows that delegation
  to nested Create activities and adds a forged-Update regression test. The
  local inbox maps the HTTP-signature key actor to the outer activity actor;
  local group Announce handling also has an origin-fetched canonical Update
  path and explicit origin-containment checks. No equivalent vulnerability is
  demonstrated by the reviewed evidence. The existing Update fixture does not
  exercise a forged embedded body against a different canonical body across
  origins; add that as a focused regression case before treating this security
  comparison as fully closed.
- ActivityPods `1ddefe9fe00754aa1adf4bcd1d0e2eb35b7188e7` compresses profile
  pictures in the browser to a 200 KiB target. Its canvas-to-JPEG path flattens
  transparency and can discard animation, so copying it would regress valid
  avatars. No general upload rewrite is justified by this UI-specific patch.
- ActivityPods `aedc43c462ac5aa75d14bc7a7118a4af03d3202c` and
  `0510fe53a4bb973bf5bf25c0ae3ef9c5509b13d2` repair orphaned Solid access
  grants and move per-contact delegated-grant generation to a background job.
  These are valuable ownership and workload lessons, but their grant graph and
  authorization model do not map directly to the local OAuth token model.
- Bonfire ActivityPub `dd21a870dba7dbdbfa32bb0d3e6d70da9a0b2c9c` includes group
  actor deletion tombstones, a Reject path for refused remote moderation, and
  group identity/lookup repairs. `7b630e8cef5892477cf0cb01213100a438b137b7`
  adds coverage for an unlisted group that accepts join requests without being
  list-visible. These are concrete Threadiverse-adjacent lessons, but each
  depends on Bonfire's actor persistence, group boundary, and moderation-record
  lifecycle. Audit local actor deletion and rejected moderation behavior
  separately before porting; no schema or runtime edit is made from this
  partial diff review.

## Boundaries and next actions

- No FE files, live services, database, migration controls, guardians, or
  supervisor state were changed.
- `erl_crash.dump` was preserved untouched.
- The previously recorded focused Mix test remains unqualified because the
  local Windows dependency build requires `arpa/inet.h`, which is unavailable
  in that environment. Separately, the Gancio-inspired FE event workflow test
  passed: 1 file, 8 tests.
- Added a dedicated cross-origin `Update` case to
  `test/pleroma/web/activity_pub/group_activity_verifier_test.exs`. It gives
  the forwarded and author-origin objects different content and asserts that
  canonicalization returns the author-origin object. The new regression is not
  yet qualified by a test run.
- Next: reconcile overlapping source-head refresh batches before reporting an
  exact remaining count; the clean Streams diff is closed by Batch 37.
- Bonfire Group actor deletion is covered locally and now preserves the actor
  and follower relationships when Delete delivery cannot be durably enqueued;
  the failure regression is in `native_model_actor_delete_test.exs`. The
  misleading native-model failure log was also corrected.
- Unauthorized remote group Deletes are rejected by validation without
  mutating the target. The already-fixed inbound correlated-`Reject` fallback
  is a separate behavior from Bonfire's outbound refusal of remote moderation.
  The latter's exact wire path could not be independently retrieved, so no
  response activity is inferred or added; that comparison remains open.

## Gancio current-head continuation, 2026-10-19

Refreshed `les/gancio` on Framagit to head
`f5fab326ead2826a669f4a5b37a2f8ca5510a610` and reviewed the behavior-bearing
patches in the seven-day window, including online-event workflows, external
event handling, location parsing, RSS/iCalendar output, settings cache
invalidation, private metadata, and plugin/runtime changes. The complete
dispositions and primary commit references are in
`docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_GANCIO.md`.

- The final ActivityPub parser state requires a location name. An intermediate
  commit made it optional, but `4cad467ec2ddb05eb681fd231e31417adcd24fe0`
  restored the requirement. Nullable and numeric-string coordinates remain
  supported; the local BE already casts and range-checks coordinates.
- Gancio's external-event action restrictions match origin ownership. Its
  private plugin metadata and home-page cache are project-specific; neither
  showed a direct local defect.
- FE review found that the event editor's Reset location action did not persist:
  it omitted `location_id` when the state became null. The FE now sends explicit
  null on edit, matching the BE's existing clear-field semantics and tests.
- Focused qualification passed for `src/actions/events.workflow.test.ts`:
  1 file, 8 tests.
- Bonfire's rejected-moderation review exposed a BE fallback gap: a valid
  correlated `Reject` for a request type without modeled local state could
  reach a missing function clause. Such responses are now debug-logged and
  acknowledged without changing follow, membership, or moderation records.
  A focused regression test was added. `mix format --check-formatted` passes;
  the focused Mix test could not reach ExUnit because the Windows build of
  `:majic` requires the unavailable Unix header `arpa/inet.h`.
- Incoming actor deletion already routes a cached `User` through `User.delete`,
  and a fetched remote actor Tombstone marks that actor inactive. Local Group
  actor deletion is now separately covered: it addresses and pipelines a Group
  actor `Delete`; enqueue failures roll back follower cleanup and preserve the
  local actor. The focused formatter check passed, but the new ExUnit regression
  remains unqualified because this Windows environment lacks the native build
  prerequisites and WSL is not installed.
