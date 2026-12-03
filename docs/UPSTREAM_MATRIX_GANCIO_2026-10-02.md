<!-- Unfathomably: UPSTREAM_MATRIX_GANCIO_2026-10-02.md
     Records immutable patch review and qualified adaptations, not completion
     of the matrix, dependency audit, or production browser soak. -->
# Gancio patch review and tag-maintenance qualification

Frozen committer window: 2026-09-22T13:59:07Z inclusive to
2026-10-01T00:00:00Z exclusive. Repository: les/gancio on Framagit.
All 28 metadata identities and timestamps match the frozen matrix rows.
Primary GitLab REST diff pagination is retained; HTML challenge responses from
the .patch endpoint were rejected rather than treated as source.

## Review depth

Twenty-six commits have complete primary diff captures and patch review.
The aggregate merge a25ff7f and dependency update 960a571 have omitted oversized
pnpm lockfiles and remain explicitly incomplete. Several merge hunks differ
from individual child hunks; child coverage does not close the merge review.
The CSV records all 28 separately. Capture completeness is not implementation.

## Qualified source improvements

- Tag pruning retains tags followed by users even after their last post is
  removed. Candidate tags are locked in ascending ID order, then reference
  checks run in a fresh READ COMMITTED statement snapshot.
- New follows lock their user for the existing subscription limit and their
  tag with KEY SHARE. If pruning commits first, the follow returns a normal
  stale-tag error; direct changesets annotate foreign-key failures.
- The scheduled tag janitor uses that shared guarded prune path, with a
  1,000-candidate batch instead of an unbounded competing delete statement.
- Eleven focused tag tests include three real two-connection races. Blocking
  is observed through pg_blocking_pids, not inferred from a sleep. Committed
  fixtures have unique identities, atomic creation, and ExUnit exit cleanup.
- Gancio's seconds/milliseconds correction prompted a local RFC 9421 review.
  Local wire timestamps already use seconds. The repair avoids deriving an
  expiry from a non-integer creation time, and fixes an existing replay test
  whose unit conversion tested an ancient timestamp rather than two hours.
  The baseline public validator already returned false for malformed times;
  this is defensive hardening, not evidence of a public 500 vulnerability.
- NodeBB's normalized tag-identity lesson is closed with ID/follow retention
  coverage. No unsupported local tag-rename endpoint has been invented.

Qualification: 29 affected tests passed, including existing tag API, cleanup
worker and HTTP signature suites. Formatting and warning-as-error production
compilation passed. Global Credo findings are retained and compared; the
repository is not globally warning-clean. The FE is unchanged in this batch.

## Assessments recorded before the qualified batches below

Object integrity proof support must be assessed against the final peer state,
with strict proof schema, exact authorized key selection, author/transport
identity separation, legacy signature exclusion and tamper vectors. The
intermediate peer implementation's first-key selection and raw payload logs
are not patterns to copy. No new cryptosuite support is claimed here.

Other open assessments cover active-session revalidation, event HTML routing,
API error messages, adversarial activity/Undo authorization, non-public event
comments, nullable event fields, embed controls, calendar CREATED/LAST-MODIFIED
metadata, and geocoding-test isolation. Peer lint relaxations, type declarations,
dependency prerequisites and duplicate merge changes are not local features.

The same-origin candidate is already covered by qualified local fetcher tests.
The narrow same-host HTTP-to-HTTPS transport upgrade does not weaken actor or
object identifier containment.

## Evidence

Primary: https://framagit.org/api/v4/projects/les%2Fgancio/repository/commits/
(append the immutable SHA from the CSV; /diff pages are retained).
Local immutable captures, raw before/after tests, lint reports and source
archives: E:\codex-state\unfathomably-matrix-tags-books-20261002.

Full clean lint, latest dependency/vendored-security qualification, other
unreconciled matrix patches, and the final all-page ten-minute soak remain open.

## Object integrity qualification checkpoint

The Gancio proof lessons now have a bounded local implementation for public
forwarded activities. `eddsa-jcs-2022` proofs use the existing Jcs dependency
and OTP Ed25519 verifier, not a new canonicalization library. The independently
published FEP-8b32 vector verifies, including fractional Place coordinates;
changing those coordinates fails verification. Legacy `signature` is excluded
from the modern proof hash as required, without mutating the received map.

The actor must explicitly delegate the exact proof verificationMethod through
assertionMethod. Inline keys and references to keys present in the actor
document are supported; unrelated first keys, contradictory IDs/controllers,
conflicting duplicate key definitions and private/mixed encodings are rejected.
No arbitrary verificationMethod URL or JSON-LD context is dereferenced.

Creation dates can be old for persistent proofs. Future creation, invalid or
expired validity intervals, unsupported purpose, interactive scopes and proof
chains fail closed. JSON depth, node count, individual and aggregate byte sizes
and JavaScript-safe integers are bounded before serialization or fetching.
Transient actor-fetch failures preserve retry classification; invalid proofs
terminate explicitly and remain visible through structured rejection logging.

This is not proof-only inbox authentication. The HTTP delivery signer, current
canonical origin document, author, identifier and public-audience checks remain
mandatory before ingestion. In particular, an old valid Update or Delete proof
cannot replay an activity the origin no longer exposes. DID resolution,
separate key-document resolution, proof generation and portable-object support
are not claimed. Unsupported suites retain the existing legacy-authentication
path. Broader HTTP key selection and proof-only transport separation stay open.

Qualification evidence: uf-integrity-20261002; 91 initial affected tests and
the final proof/forwarding/identity suites after aggregate-size hardening.
Formatting and warnings-as-errors production compile passed. Full repository
lint remains an existing nonzero baseline; this checkpoint requires no new or
worsened findings. FE source and its served artifact are unchanged.

## Event calendar qualification checkpoint

Gancio 414c265 and fd4f4aa now have qualified local adaptations.
The existing narrow Ecto Event contract already accepts nullable content and
summary, full ISO published/updated timestamps and quote-policy maps. New
regressions retain those wire shapes, reject an end instant preceding the
start, and accept equal instants expressed through different timezone offsets.
This does not copy the peer's loose unknown-field schema or invent new fields.

Calendar downloads now use canonical ActivityPub UID rather than a local
database object ID, retain CREATED/LAST-MODIFIED and revision DTSTAMP in UTC,
and expose cancellation status. Equal endpoints omit DTEND, as RFC 5545
requires an emitted DTEND to be later than DTSTART. Source metadata remains
absent when unavailable; the cached object revision is only a DTSTAMP fallback.
Physical name-only/plain-address venues, valid GEO and online-only joining
links survive export. URL maps/lists resolve to a safe public link.

A focused local encoder owns fixed calendar property names, CRLF framing,
TEXT escaping and 75-octet UTF-8-safe folding. This avoids relying on missing
CREATED/DTSTAMP/LAST-MODIFIED fields and non-standard MODIFIED behavior in the
locked ICalendar struct without patching or vendoring the dependency.
The standard's relevant properties and framing were checked against
https://www.rfc-editor.org/rfc/rfc5545 .

Malformed cached start times return a client error rather than MatchError;
malformed optional metadata is omitted. Private, nonexistent and non-event
calendar/attendance links return ordinary not-found responses instead of
falling through a visibility with-clause. No remote fetch or invitation occurs
during export; the existing visibility/scopes gate remains mandatory.

Qualification: uf-events-20261002, affected calendar/controller/validator and
existing Mobilizon/Gancio transmogrifier suites; formatting and warning-as-error
production compile. Exact counts and retained lint baseline are in release.json.
FE remains unchanged. Event HTML negotiation, geocoding isolation, embed/session
and activity authorization assessments remain open. Wider matrix, clean global
lint, dependency/vendored audit and final ten-minute all-page soak are not closed.
## Activity authorization and complete HTTP origins (2026-10-10)

Reviewed the primary Gancio ActivityPub handlers, follows, reactions, actor
lookup, RFC message signatures and outbound signature hunks retained in the
aggregate primary capture a25ff7f10eb712df36cb560ce9afe15afcfd9e90.
The useful lesson from the activity-authorization assessment is an explicit
same-origin authority boundary, not unconditional acceptance of an activity.

Native Create already binds the envelope to the object's author and audience.
Undo checks the stored activity owner; Follow checks known active actors; Like
checks visibility; Delete checks stored ownership and explicit moderation;
Update binds the existing author and preserves immutable object identity.
These contracts must not be replaced by peer-specific permissive dispatch,
raw inbox-payload logging, or an unverified proof-only mutation path.

The comparison exposed hostname-only containment in three native owners.
HTTP and HTTPS, or different TCP services on the same DNS name, are distinct
origins and must not acquire one another's object authority. Containment now
owns the shared scheme, case-insensitive host and effective-port comparison.
It rejects malformed/non-HTTP identifiers, userinfo, control bytes and invalid
ports. Canonical path differences, explicit default ports and legitimate
same-origin custom ports remain compatible. Common validation and Create use
that same boundary; the protected remote-parent exception reuses it.

The corrected old-code diagnostic ran 22 cases: 15 assertion failures and
seven passing controls, including two real stored-object Delete failures.
The first diagnostic also exposed a missing Constants macro requirement in
the new fixture; that harness failure was corrected and is not counted as
evidence of a product defect.

Qualification uf-native551-origin-qualification: 260 cases passed, zero failed,
excluded or skipped. The 22 new origin cases passed alongside existing
containment, Create, Delete, local/remote group moderation, Undo, Follow, Like,
Announce, Update, PeerTube editing, Event, HTTP identity and integrity-proof
controls. All seven private-run gates passed; source remained unchanged,
the private PostgreSQL instance stopped, and no owned processes remained.
Source digest: 60e1120de2abe352590b758d1d9db15cd352bd444c244c2b63923cf3351bb394.
Test report: 666eb71a7a7a3afadd25f6caee64434eba8606c90f02a59300a595fdfa9ca456.

Selected strict warning, consistency and readability checks passed across
the amended runtime owners and new fixture. Design/refactoring suggestions
remain tracked separately under the agreed release policy. This closes the
source assessment for 6a24f8e139e5d8ee540fbba6810cd4a1e55696d6, subject to the
pending HA rollout and post-deployment checks. Exact named-key binding and
proof-only transport are separate assessments and remain open. No frontend
source change or production activity was needed for this backend repair.

<!-- End of UPSTREAM_MATRIX_GANCIO_2026-10-02.md -->

## Exact named signing-key authority (native-api-ui-611)

The immutable Gancio key-lookup and key-management patches informed this native repair.
The corrected baseline produced 3 passing controls and 7 assertion failures:
undeclared names, cross-key borrowing, foreign ownership, contradictory controllers,
conflicting id/@id aliases and anonymous historical-key borrowing verified incorrectly.
Baseline report SHA256: 49a4ba28d55d1f614e2e24e11efaf41e858854574016611c5323b3966529af6f.

Current and rotated keys now retain their actual names and actor ownership.
Both legacy HTTP signatures and RFC 9421 select that exact declaration before
verification. RSA arrays survive actor import; named history is bounded to five
entries and sixteen keys. Old unnamed caches and descriptive snac PEM text remain
compatible. Missing RSA names in older mixed-method caches receive one cooldown-bound
actor refresh, including a failed-fetch cooldown, rather than an anonymous fallback.

The source-bound 557-case cohort passed with 26 new actual signed-request, import,
rotation and recovery controls, no failed or excluded cases, unchanged source,
a stopped private database and zero owned residual processes.
Test report SHA256: 60ccf5e9d6deebe69f50fe159599586acc504453f4752d075fc8d4d71f332126.
Final source foundation SHA256: e4b64ad69292edec6463671908c69f440184add5ce1901b4ca0dee0c6b947c09.
The full-tree all-priority warning/consistency/readability gate passed with zero
selected issues. Design/refactoring suggestions remain separately tracked:
the retained 3,418 baseline is not claimed as a fresh complete design scan.

Harness-only failed runs remain recorded. The rotation fixture now supplies the
required profile name; three existing lookup mocks follow the new exact-key owner API.

This completes the retained exact HTTP key-authority assessment for
311f583d87bb639c5386712bd5c52d03e1cad5b8 at source qualification, pending release proof.
General separate-key-document resolution and proof-only inbox admission remain open
under 900b727bbb04761a9bec8895173b8679dc982d2a and
28181f0c8198848262158e405a87d9ff37de2fa7. No unsigned inbox bypass, RSA integrity-proof
suite, external-context loading or complete stock-platform qualification is claimed.
