# Upstream Matrix Patch Review, 2026-10-19, Batch 45

## Scope

This pass screened the recent Mastodon UI and API changes that were not present
in the earlier batch reports. It focused on changes with a plausible analogue
in Unfathomably FE or BE, rather than copying Mastodon's framework-specific
implementation.

## Findings

### Status edit history does not preserve quoted-status context

Upstream commit `3d855f9c9131d232a62830f8a6f8bb7a57a6d8d4` adds an optional
`quote` to `ApiStatusHistoryJSON`. Its quote representation distinguishes an
accepted quote with an embedded `quoted_status` from states where that status
must remain null. Nested quotes are represented by an ID rather than recursively
embedding an unbounded status tree.

Unfathomably BE's status-history renderer and OpenAPI response do not currently
include quote data. Unfathomably FE's `StatusEditRecord` also has no quote field,
so it would discard such data even if a backend sent it. This leaves a concrete
history-display gap for edits that add or remove a quote.

This was not implemented as a blind payload addition. Existing BE quote
rendering applies viewer-specific visibility checks, including for private and
direct posts. A history implementation must apply those same checks to each
historical snapshot and must not fetch an uncached remote quote while rendering
the history endpoint. The FE change should preserve the quote state and render
the quoted status only when the response provides an authorized embedded
status. This remains an actionable follow-up requiring a shared, visibility-
aware history quote renderer plus corresponding BE and FE tests.

### Nullable attachment metadata is already handled

Upstream commit `5204e8ab940f870dbf13863ee92c48febfc4eedb` makes attachment
metadata nullable and guards its reads. FE attachment schemas already normalize
missing or malformed metadata to an empty value, and aspect-ratio rendering
checks for finite positive dimensions. No change was warranted from this
commit.

### Unsaved-composer warning is not a direct improvement here

Upstream commit `c9f4bb23` warns before closing a tab when the composer has
unsaved changes. Unfathomably FE persists and recovers drafts, including ordinary
typing, so adding the same prompt without evidence of draft loss would create
noise rather than protect data. No change was warranted from this commit.

### Shift-click quick boost is already supported

Upstream commit `afdbc45a` restores Shift-click quick boost. Unfathomably FE
already implements this action and has status-action policy coverage. No change
was warranted from this commit.

## Not dispositioned in this batch

The quote-notification presentation and minimized-composer resume changes were
not included in the findings above. They require a separate targeted behavior
comparison before being counted as reviewed.

## Result

This was a source-review batch only. It made no BE or FE runtime changes and
ran no tests. The quote-history gap is retained as an actionable finding; the
other three reviewed changes are either already covered or not appropriate to
copy without a demonstrated data-loss case.
