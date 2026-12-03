# Current Matrix Patch Review, 2026-10-23, Batch 13

## Reconciliation

- The legacy ledger and current matrix-patch review are separate workstreams.
- Legacy Batch AF is the Gancio actor-key URL disposition. It is already
  reflected in `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md` at 1,372
  dispositioned, 40 open-revalidation, 1,412 total.
- Legacy Batch AM is NeoDB work and remains in the legacy lane. Its qualification
  notes do not change the current-patch commit count.
- The current-ref refresh observed 54 commits across 10 changed refs; 44 of 54
  refs were unchanged. The refreshed-head CSV is an observation checkpoint, not
  a claim that every commit in those ranges has been reviewed.

## Current patch ranges closed in this batch

### Discourse: 19 commits

All 19 commits in the refreshed Discourse compare range now have a disposition.
Seven were already covered by earlier current-patch receipts and are carried
forward by exact SHA rather than counted twice. The other twelve were newly
reviewed at patch/file scope:

- `c748fac8e83c116b554984e3703ad1034f1e9a7b`: system-test JavaScript source
  position optimization; test runtime only.
- `def5934727ee2bb41556ac40bab690acf1e62beb`: correlate SES bounce webhooks
  using the original message ID; no equivalent inbound SES/SNS bounce workflow
  exists in this application.
- `407ee01cbbb0b0f96a16b7fe2feb31163ad5c172`: Chromium internal-page and
  browser-test startup flags; test harness only.
- `8ba30fd888395fd3cbc8c596dc7e8097946d01e3`: Discourse gamification form
  migration to its FormKit components; plugin-specific UI.
- `e1ad97c20d7c1d9433b3be4b410f97ad1c172184`: remove an obsolete
  `flag_type` automation filter; no matching automation contract.
- `06ca4ae7f94db4e2f6503068b373cebe83aa7bc6`: preserve a recently reopened
  Discourse reviewable from age-based auto-resolution. This prompted a local
  janitor comparison described below.
- `cbcbf8de7677278cf24c3615831d19e00f3e23de`,
  `e188e9571fed4bf7917783d4ea4ee8290f4046f8`,
  `46b3e2239ebdadc4ec2118a61b61e7175a6b5255`, and
  `f043742e4126d875fd6d95db816f8bda0c696e25`: Discourse JSON:API resource,
  service-contract, and create-request architecture. Unfathomably does not
  expose this JSON:API write surface; its Mastodon/Pleroma APIs use OpenAPI
  request validation, so importing the framework is not justified.
- `a78f9c4cc6616af6739b9652f59b1b0260fcbee5`: generated translations only.
- `ce0a7711575d95a66ed9b9ff513cca7130579e5a`: Discourse Data Explorer admin
  forms; platform-specific UI.

The seven carried-forward commits are `995c593aba14acad5a39b1ae84623b6283689cbf`,
`7c47e8d7fd006758f76059f586b3aac3772e15d8`,
`274ae7858cd24fe9b9e4e837d1aaf603e0ba183a`,
`38990c8fce5fa68252dcba4772228ce983b1a3bc`,
`23949cfdec87c246fa54c3830dd52f4f10d131ad`,
`a64dc185f042d17b1786766856b5627376c1e806`, and
`c28a253205e3324d21d3952303a9e44664400267`. Earlier receipts cover the
Discourse-specific flag notifications, moderation transitions, wiki cooldown,
JSON:API validation, Ember helper migration, advanced search, and workflow
merge-node behavior. None has a direct local counterpart requiring a port.

### dokieli: 1 commit

`74cedf2bca437f806175a708de3f2a00574e4295` replaces annotation visibility
and encryption toggles with explicit menus, descriptions, and tests. These
controls govern dokieli document annotations and its local encryption/key
store, not ActivityPub statuses or our existing message-visibility contract.
Adding a similar-looking encryption control without that data and key model
would misrepresent protection, so no UI-only port is appropriate.

### Misskey: 7 commits

Four commits in the refreshed range were newly dispositioned:

- `be48948adf7770cf243a8a4d8c4eaa37150e9418` replaces unbounded hashtag
  normalization with a length-aware helper and bounds public hashtag lookup
  input. This exposed an applicable federation boundary: the local
  `TagValidator` lowercased remote hashtag names without a size guard. The BE
  now ignores optional hashtag names over 2,048 bytes before conversion and
  also checks the converted byte length. Boundary regressions were added; they
  have not yet been run.
- `8da0de6b70db4f2d139cff0a7a710353f9147923` is a broad Misskey dependency
  and lockfile refresh. Its package versions and workspace constraints do not
  map directly to the Elixir/Soapbox stack; no dependency was changed from this
  commit alone.
- `2ef5eae959961f90f56fe9129e21a61a1c71f9e8` adds translations for a
  Misskey-specific sensitive-media selection error; it does not change the
  underlying media behavior.
- `59d680126ec1a607daf7720db9c72172d3290dfe` changes only the changelog to
  record a security fix associated with the preceding normalization work.

The three carried-forward commits are
`3e01e6ed2eb0f8726216caa62f8c4e81dee2ea35`,
`e60942b3f2e3b3e96029143d0b342800bc902148`, and
`2dd2e114b72dc256bdfa0ce88a8387f5cf6bd348`. Prior receipts cover room
invitation block checks, normalized prohibited-word matching, and the release
changelog update. Do not count them again.

### Manyfold: 6 commits

The complete range is reconciled against earlier patch receipts:

- `bea4de3cae0edff2b3ff1f4075cafd69243c650f` and
  `095a74bc72c5097a5bb6a155a079b889909325c7` update Browserslist and merge
  that dependency change; already covered in earlier batches.
- `88f8bcda998b4f3820741e1122cc7e1b9f7e3cd5` adds media-type aliases for
  additional model formats, and `fa2440d33aadf7826a71d706b336e05a4a314865`
  adds VTKHDF. Both were previously reviewed. The current local viewer supports
  STL, OBJ, and PLY; MIME registration alone would not make the other formats
  viewable, so no FE alias was added.
- `3469358f097b362d5de30b18ba32dde98b8d68a9` adds the VTKHDF translation;
  already covered.
- `8038b4c76d5d75d4ebffc8faa588a8fd868c5283` is the PR merge. Its changed
  files are limited to the media-type registry and translations for the
  reviewed changes; no additional behavior was hidden in the merge.

### Lemmy: 1 commit

`92e077b5586edc9aa4659481cad334988162ece9` adds an ID tie-breaker after
published-time sorting for comment and registration-application lists. This
exact SHA was already covered by an earlier receipt. The local ActivityPub
context collection orders by activity ID, and the replies collection uses
integer object-ID keyset pagination, so neither path has the timestamp-only
cursor ambiguity fixed upstream. No code change is needed.

### Mastodon: 8 commits

All eight commits in the refreshed range are dispositioned. The two behavior
changes, `b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3` (UTS-58 address handling)
and `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f` (Redux devtools), were already
reviewed in earlier batches. The other six are a Kaminari version bump,
AWS SDK Core and S3 version bumps, a Ruby toolchain pin, a GitHub action bump,
and generated translations. These Ruby-specific dependencies and test/UI
changes do not map to the Elixir/React stack. No source change is justified.

### Sharkey: 2 commits

`113d24640106e2d251c4c5eacb19a94ed5629ca2` fixes mention insertion in a
plain-text composer by treating an empty string as an insertion boundary;
`a60574a5a62cd797c43b14fdfd663066eb9e646e` is its merge commit and adds no
separate behavior. The local FE compose path uses Lexical mention nodes rather
than interpolating a mention into a text string, so the same leading-space bug
does not map to this editor architecture. No FE patch is justified.

### Forgejo: 2 commits

`1d9703c28a34dd8e35b37703cd4fa4d320da63d2` fixes log availability after a
skipped final Forgejo Actions step and was covered in an earlier receipt.
`f36a03136c2579782020d03eb3d473a5535f12c4` repairs deletion of stale
`refs/pull/*` entries during Git push mirroring. That is Forgejo repository
storage behavior; Unfathomably does not host or mirror Git repositories, so
there is no local code path to port it into.

### WordPress ActivityPub: 2 commits

`efd675fe9744cbdb301f1bbe913a3e4591df5ca8` preserves underscores in
WordPress hashtags and was previously reviewed against local hashtag parsing.
`7dc8a6d66f83b599f9e37922071c914a6c735509` lets reaction buttons inherit the
WordPress theme font. The former is already dispositioned; the latter is
WordPress theme presentation rather than federation behavior. No new patch is
needed.

### Hollo: 6 commits

The five implementation and test commits
`2837c6e40e35afe16657ba4e4301efb2208e794f`,
`67ed18bc7df551de065c3fdb739cd4ab1aac89aa`,
`a4867ed6beb849b7cebe04f6ea71afa89ff8871b`,
`e62b11e4d1e37db8fd945abf79b034e63f742d29`, and
`4e7ea63045f46da3cd92692aa47a3e3f3b7f972a` were reviewed in earlier
batches. They cover configurable Markdown extensions, abbreviation handling,
real-server federation tests, and protecting test credentials in transit.
Current HEAD `55879f5beb58c7ce604b13e3897cf596f058f0ca` merges that reviewed
work. Its merge diff introduces no additional independent federation change.

## Local janitor comparison

Discourse protects a review item reopened recently from an age-based queue
action. The corresponding Unfathomably cleanup paths do not make that unsafe
assumption:

- `GroupDiscussionCleanupWorker` requires both `inserted_at` and `updated_at`
  to be older than the retention cutoff, then checks local interactions and
  retained-object references before deletion.
- `LocalStateCleanupWorker` limits expiration to abandoned, unconfirmed local
  registrations and rechecks eligibility while holding the user row lock.
- Expired backup and OAuth cleanup use their own explicit expiry/retention
  fields; they do not auto-resolve a reopened moderation record.

There is no matching local reviewable state machine. No code change is justified
by this Discourse fix.

## dokieli and Discourse disposition

- Newly dispositioned in this batch: 26 commits (12 Discourse, 1 dokieli,
  4 Misskey, 6 Mastodon, 2 Sharkey, and 1 Forgejo).
- Discourse range total: 19/19 dispositioned, including seven carried forward.
- dokieli range total: 1/1 dispositioned.
- Misskey range total: 7/7 dispositioned, including three carried forward.
- Manyfold range total: 6/6 reconciled with prior receipts.
- Mastodon range total: 8/8 dispositioned, including two carried forward.
- Lemmy range total: 1/1 dispositioned; its SHA was covered previously.
- Sharkey range total: 2/2 dispositioned.
- Forgejo range total: 2/2 dispositioned.
- WordPress ActivityPub range total: 2/2 dispositioned.
- Hollo range total: 6/6 reconciled with prior receipts.
- Closed range total: 54/54 commits across ten changed projects. This is the
  refreshed compare-window count, not a lifetime unique-commit total; the
  global exact-SHA join against every earlier receipt is still pending.
- One BE source boundary and focused regressions were added, and both BE
  changelogs were updated. The new test has not yet been run. FE source,
  builds, and deployment were not changed or run in this batch.

## Next

Refresh matrix heads before opening the next current-patch window. Continue the
legacy ledger from its 40 open rows as a separate task. Reconcile prior receipts
by repository and full commit SHA before publishing a lifetime unique-commit
total.
