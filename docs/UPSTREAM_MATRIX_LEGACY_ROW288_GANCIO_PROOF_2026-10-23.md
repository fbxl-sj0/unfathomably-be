# Legacy Matrix Ledger: Gancio inbound integrity proof follow-up

Date: 2026-10-23

Scope: historical legacy ledger data ordinal 288 only. This receipt does not review current repository heads and does not authorize product-source changes.

## Exact row and primary evidence

- Ledger data ordinal: 288
- Repository and SHA: `les/gancio@28181f0c8198848262158e405a87d9ff37de2fa7`
- Subject: `verify inbound Object Integrity Proof`
- Disposition retained: `local_integrity_proof_transport_assessment_open`
- Official patch files and exact diff SHA-256 values:
  - `server/federation/object_integrity_proof.ts`: `F85560B115B15B92D8E62B94DC3CE23BC46ED019DF027776F9194D22A598191E`
  - `server/routes/federation/u/[name]/inbox.post.ts`: `725D069378B3654866BB647F21B4D9D6604BED8A76D1A3763D95776B357A8767`

The immutable patch verifies an embedded proof, passes the resulting proof actor to `handleActivity`, and still requires an HTTP-signature-derived activity actor; a missing valid signer returns HTTP 401. Therefore this change is not proof-only inbox admission. Existing local audit evidence covers proof verification for forwarded public activities, not a generic inbound proof-to-handler path. Whether to adopt broader inbound proof verification remains open pending a focused security and interoperability comparison.

## Ledger accounting

- CSV SHA-256 before: `4FC8930D5FC474FFFD34381F7FF6159EA2DC67F7506B77EE0F224855A1F78681`
- CSV SHA-256 after: `57D3B7B2C5FDF9F92C1CB20B6CE00AB666B98B2C6B0E477C9AD82ACB75658B63`
- Data rows: 1,412
- Open dispositions before / after: 14 / 14
- Open data ordinals preserved: 57, 288, 425, 533, 555, 556, 557, 632, 653, 715, 773, 811, 1082, 1344
- Rows dispositioned in this slice: none; evidence on row 288 was augmented, and it remains open.
- Next cursor: data ordinal 288.
- No current-head review note, product source, changelog, migration, guardian, supervisor, production database, test, build, deployment, or service was touched.