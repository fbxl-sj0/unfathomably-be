# Native upload lifecycle and clipboard comparisons

## Reviewed primary lessons

The following previously read patches were reused with their hashes verified;
this batch does not claim another primary fetch or repeated initial screening.

- Discourse `d388a1cdda6ece0830137071e74437dead520f7d`, successful uploads reporting
  cancellation. Primary SHA-256:
  `7a5fe7c84662a1a532e0c189f4148057906786da50aa1cb1fd248196d710633e`.
- Discourse `e7e3aeabad9584be4d24f207648f7361e7ebe8ea`, pasted code language and
  trailing-line preservation. Primary SHA-256:
  `da6be745671fd4c1f9875da1b42a216a7484d94f12691fc53c12e18e704c1b94`.

## Upload repairs

The native uploader did not use Discourse's generic file-removal cancellation
event, but tracing its actual lifecycle exposed related defects. Its async
thunk returned before resize, upload and processing had settled; duration-read
failures escaped the callback path; unexpected processing responses could leave
a pending attachment without success or failure. Probe URLs also survived
completion. These were native source problems, not presumed federation noise.

The upload promise now covers the transfer and processing result. Request
failures settle one failure callback; completed media settle one success
callback. Completion callbacks sit outside the request catch so a UI exception
cannot turn an already completed attachment into a second terminal outcome.
Attachment IDs are validated and URL-encoded; a processing result cannot silently
replace the requested attachment with another ID. Existing v1/v2 selection is
preserved, with ready creation responses and compatible pending responses handled
explicitly.

Processing polling is bounded by both elapsed time and attempt count, and its
wait is abortable. Transport timeouts remain the HTTP client's responsibility.
This is not a claim that an unresponsive custom transport has a hard wall-clock
deadline. Ordinary backend failures remain visible rather than being silenced.

Each draft now has a transfer generation separate from the publication
idempotency key. Reset/redraft invalidates old callbacks; action-owned controllers
abort discarded transfers. Text edits, emoji insertion, sibling completion and
removing completed attachments do not invalidate other transfers. Progress
aggregates the batch byte totals rather than dividing all loaded bytes by one
file's total.

Video duration probes retain the recorded-video Infinity workaround, but now
settle on invalid metadata, cancellation and a 30-second local-probe deadline.
They remove listeners, stop/release the decoder and revoke their blob URL before
settling. Cleanup errors do not leave the promise pending.

## Clipboard applicability

The peer code-paste defect belongs to ProseMirror HTML-to-Markdown conversion.
Unfathomably's shared composer instead uses Lexical `PlainTextPlugin`. Native
Worlds forms use ordinary textarea controls; the shared textarea renders a real
`textarea`. The native workflow directory contains no clipboard override or
ProseMirror/to-Markdown paste path.

Five tests dispatch clipboard events through the real shared editor. Copied
code indentation, blank lines, final newline and manually written language
fences retain their text representation; HTML language classes do not rewrite
that text. HTML-only input is not imported as executable markup. Pasted files
still use the explicit upload handler. No rich-editor conversion or speculative
language inference was added merely to imitate the peer implementation.

## Evidence and limits

- Forty new cases: 16 media upload, nine draft ownership, ten video-probe and
  five clipboard contracts.
- All 95 tests pass across seven files, including the existing 49 reducer,
  four upload/publication-action and two real event-editor controls.
- Strict lint passes across all nine changed frontend source/test files, with
  zero allowed warnings and no disabled rules.
- Exact original upload/probe owners fail three selected behavioral assertions.
  No raw-reset ownership baseline against the old exported API is claimed;
  its old unconditional callback path and the new real-reducer regressions
  establish the ownership comparison.
- The first qualification attempt exposed an incorrect patch location in the
  emoji helper. It was corrected and an emoji regression added. A baseline
  config wrapper that failed to evaluate the canonical Vite function ran zero
  tests and was rejected, then corrected. Neither is counted as an additional
  original-code defect.
- Detailed exits, report coverage, source hashes and retained evidence are in
  `native-098-qualification.json`. Consolidated release/dependency/security,
  matrix, HA deployment and browser-soak gates remain open.

Only companion documentation/changelog alignment changes in the backend tree;
the upload implementation belongs to the frontend. No production activity was
created. Existing dependencies were reused; no extra build tree or full backup
was produced. Owned staging cleanup remains pending after the earlier tool
policy rejection, and no alternative deletion method has been attempted.

<!-- end of UPSTREAM_MATRIX_UPLOAD_LIFECYCLE_2026-10-05.md -->
