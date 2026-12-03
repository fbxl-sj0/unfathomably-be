# Legacy Matrix Ledger: Gancio exact-key row 280

Date: 2026-10-23

Scope: close only the historical-ledger assessment for the exact named-key selection and material-binding behavior in data row 280. This is separate from current-head patch review. No BE/FE source, changelog, current-patch receipt, test, build, or deployment was changed.

Canonical ledger: UPSTREAM_MATRIX_WINDOW_2026-10-01.csv
Backup: UPSTREAM_MATRIX_WINDOW_2026-10-01.csv.pre-row280-20261023T223637Z.bak
Pre-edit ledger SHA-256: 814CF5EEF531D9A84CCBD60705BA4D1091FD948618646AD888C6B7F2D0737D1D
Post-edit SHA-256 (computed from the exact output bytes before replacement): 4FC8930D5FC474FFFD34381F7FF6159EA2DC67F7506B77EE0F224855A1F78681

## Upstream patch evidence

Gancio commit 900b727bbb04761a9bec8895173b8679dc982d2a (https://framagit.org/les/gancio/-/commit/900b727bbb04761a9bec8895173b8679dc982d2a) changes four federation files. The official Framagit API supplied the complete diff:
- server/federation/httpsignature.ts: select and verify the key returned for the exact key ID. Diff SHA-256: 8171CBC2E8C008ADA2A25D515DC58B0D7A6FDE45BF3C20B9A60F76E6EE4BF670.
- server/federation/keys.ts: use a shared typed algorithm map and skip unsupported imported key types. Diff SHA-256: A67F260714559E866B2A9EFA991DA0B106A7026EA95EF5E6745CD8010C7D9331.
- server/federation/object_integrity_proof.ts: verify the proof with the key resolved for its named verification method and return that actor/key pair. Diff SHA-256: F566745CC31C88A1AF53E83C9EB07D03369986249D92D9D303671F86269F7B90.
- server/federation/rfcsignature.ts: use the selected named key for RFC 9421 verification. Diff SHA-256: A4814DA3EFDAC38291DEDBCD6C64D5234DF05F49492631B12546C750F1A59434.

## Native comparison and disposition

The canonical BE has exact actor/key binding in the HTTP signature path (Pleroma.Keys.signature_public_keys/2 and Pleroma.Signature) and in DataIntegrityProof through explicit verificationMethod plus assertionMethod delegation. Inspected regression cases cover secondary named keys, rejection of undeclared/mismatched IDs and conflicting ownership, exact RFC 9421 key choice, FEP-8b32 verification, and proof-key delegation/ambiguity failures. The existing Gancio named-key source qualification records 557 passing cases with zero failures/exclusions; its full release qualification remains pending. No tests were rerun in this batch.

Row 280 is closed as native_exact_named_key_and_proof_authority_source_qualified_closed. This is a source-level native-equivalence disposition, not a deployment claim. SharedKeyDocument intentionally limits separate-key fetching to bounded same-origin delegated shared documents; general cross-origin key-document dereferencing is not claimed.

## Explicitly unresolved

Data row 288 (28181f0c8198848262158e405a87d9ff37de2fa7, "verify inbound Object Integrity Proof") remains open. Gancio passes its verified proof actor into inbound handlers while still requiring a valid HTTP delivery signature. The local evidence inspected here shows a narrow forwarded-public-activity proof verifier and strict proof-key validation, but does not establish the same generic inbound proof-to-handler behavior. Proof-only inbox admission remains unsupported and is not proposed.

## Ledger counts

- Before: 1,412 data rows; 13 open rows.
- Closed in this batch: data row 280 only.
- After: 1,412 data rows; 12 open rows.
- Next deterministic open cursor: data row 288.
- Remaining open ordinals: 288, 425, 555, 556, 557, 632, 653, 715, 773, 811, 1082, 1344.

<!-- End of legacy row-280 receipt -->