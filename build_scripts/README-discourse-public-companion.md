# Discourse public companion evidence

This companion binds the captured Discourse qualification to candidate
`e2cae419e11cf67f08971b42e0911536ad72b4b2947d4a6e3d94800e6322a012` and the
public category actor
`https://matrix-piefed-b.social.fbxl.net/ap/actor/03881a1f15d915fb5e7a481295641d2f`.
It reads local evidence only. Prepare and validate do not contact Discourse,
the backend, or production.

## What this bundle proves

The bundle contains eight phase summaries derived from raw receipts:

* Retained-fixture protocol smoke, bound to the exact script and worker hashes.
  It does not claim a cold bootstrap.
* Browser topic publish and reply, with native database verification of the
  category, topic, parent, and ActivityPub identities.
* Edits in both directions and a deleted reply.
* Stock retry after an observed QA 502, with one native post on retry attempt
  two. The original controller failure is retained. Its public serializer
  omitted `category_id`; native category evidence supplies that missing field.
* Two concurrent local posts, each delivered once into a different native
  topic in category 5.
* Group follow and unfollow in both directions.
* Public actor audit over verified TLS and native reply-deletion evidence.
* Pinned source archive and runtime inventory verification.

The B2 publish passed. The following combined B2 composer action reported
`Visible composer did not address the followed Discourse category`; its log and
visible page context are retained, and native inspection confirms the failed
attempt's reply was in category 5. The separate B3 reply then passed with a
measured stream update. The retained raw B2 failure log does not contain a
separate process exit receipt, so the summary does not invent one.

The pinned peer is a locally built image from the recorded Discourse core and
ActivityPub plugin archives. It is not an official registry image. Its source
mount was writable. The final source-guard run found no source drift across
28,386 guards and no unexpected extra files; dependency and generated-file
inventories are separately hash-bound. This is a point-in-time provenance
check, not a read-only-mount or cold-start claim.

Sixteen of eighteen matrix capabilities passed. The pinned stock plugin did
not expose remote group moderation or a federated group moderation log; those
two capabilities are recorded as unsupported with explicit reasons.

## Preparing the bundle

Use `unfathomably-discourse-public-companion.py prepare` with an empty output
directory, the audit report, and one `--file KEY=PATH` for every key in
`DISCOURSE_PHASE_FILES` in `unfathomably_public_companion.py`. The accepted keys
are:

`protocol_result`, `protocol_identities`, `protocol_log_verification`,
`protocol_scope`, `protocol_log`, `protocol_source`, `browser_publish_log`,
`browser_failed_reply_log`, `browser_b3_receipt`, `browser_b3_log`,
`browser_native`, `local_edit`, `native_edit_original`, `native_edit_updated`,
`retry_original`, `retry_qualification`, `concurrency_api`,
`concurrency_native`, `audit_run`, `audit_log`, `audit_native`,
`stock_provenance`, `stock_container`, and `stock_source_receipt`.

The producer rejects missing or extra phase files. It derives `run.json` and
`native.log` from those receipts, then the shared validator checks every
digest, the candidate, the public actor, and the backend origin before writing
the bundle. Existing output is never overwritten.

Replay a prepared bundle with:

```powershell
python build_scripts/unfathomably-discourse-public-companion.py validate `
  --directory <bundle-directory> `
  --base-url https://matrix-piefed-a.social.fbxl.net `
  --identifier https://matrix-piefed-b.social.fbxl.net/ap/actor/03881a1f15d915fb5e7a481295641d2f `
  --candidate-sha256 e2cae419e11cf67f08971b42e0911536ad72b4b2947d4a6e3d94800e6322a012
```

The focused replay test uses the prepared bundle through environment variables:

```powershell
$env:UNFATHOMABLY_DISCOURSE_COMPANION_BUNDLE = '<bundle-directory>'
$env:UNFATHOMABLY_DISCOURSE_CANDIDATE_SHA256 = 'e2cae419e11cf67f08971b42e0911536ad72b4b2947d4a6e3d94800e6322a012'
python build_scripts/qualification-discourse-companion.test.py
node --test build_scripts/unfathomably-native-workflow-contract.test.cjs
```

These checks qualify this QA candidate only. They do not authorize a version
bump, production deployment, or a claim that the wider compatibility matrix is
complete.
