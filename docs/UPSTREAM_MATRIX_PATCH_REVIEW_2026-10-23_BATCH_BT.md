# Upstream matrix patch review: WAFRN

## Scope

- Repository: WAFRN / Blacksky, current `main` head `eb538e20402244b9335f6548369cb658d8beb9da`.
- Review is limited to ActivityPub behavior relevant to Unfathomably. The upstream merge spans 248 files and also contains substantial Blacksky-specific AT Protocol work; this is not a claim that every unrelated file in that merge was audited.

## Disposition

- ActivityPub poll votes use a contentless `Note` with an option name and a reply target. WAFRN validates the poll state, option, trusted inline object, blocks, and duplicate vote before applying the vote. Unfathomably already supports this vote form.
- A local compatibility repair prevents a body-bearing reply `Note` from being misclassified as an `Answer` merely because it has a `name`. The regression test was added but remains unqualified: the Windows test build stopped on a missing `arpa/inet.h` platform header. No passing-test claim is made here.
- The `toot:votersCount` JSON-LD term is already available locally.
- Bluesky-mirror reply ancestry recovery is already handled by the AT Protocol bridge and thread-fetch worker.
- Petition and remote-object origin checks have local equivalents in the remote fetch pipeline; no relaxation of origin validation is warranted.
- Blacksky poll, chat, and Bluemoji lexicons depend on ecosystem-specific AT Protocol services and are not portable ActivityPub patches.

## Result

The matrix-relevant ActivityPub changes reviewed here have local equivalents or are intentionally non-portable. No additional source change is justified by this slice. The WAFRN matrix lane is dispositioned at patch-review level; its focused regression test remains unqualified, and the upstream merge's unrelated non-ActivityPub code is outside this disposition.

Current matrix patch-review coverage after this batch: not a valid completion ratio; global numerator unreconciled to 52 lanes lanes dispositioned. Iceshrimp JS remains the one open lane.

<!-- end of BATCH_BT.md -->
