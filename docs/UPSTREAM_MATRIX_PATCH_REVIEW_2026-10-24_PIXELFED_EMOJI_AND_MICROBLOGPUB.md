# Current-patch review: Pixelfed emoji import and microblog.pub

Date: 2026-10-24

Scope: Continue the saved current-patch matrix audit without changing its CSV,
the separate PieFed gallery row 635 receipt, or the historical commit ledger.

## Pixelfed remote emoji import

Upstream reference: [Pixelfed commit 6fb6496](https://github.com/pixelfed/pixelfed/commit/6fb6496)

The commit validates that the fetched ActivityPub document ID host matches the
host used to fetch it before deriving a `(shortcode, domain)` storage key. It
also keeps the old emoji media file until replacement bytes have been stored
and the new path has been persisted.

This is not a direct source port for Unfathomably. The inspected
`Pleroma.Emoji` module builds its runtime ETS cache from local emoji files and
returns remote `EmojiReact` icon URLs; it does not import remote emoji files
into a `(shortcode, host)` database table or delete old files during remote
re-import. The collision and stale-file failure modes in the Pixelfed change
therefore do not exist in that path. The existing local emoji-pack transaction
and recovery code is a different lifecycle and is intentionally unchanged.

Disposition: no code change. If a persistent remote-emoji importer is added in
the future, it should bind the declared actor/object host to the fetched host
and use stage, persist, then retire ordering for cached media.

## microblog.pub current-head slice

The official SourceHut project page resolved its default-head commit to
`9c8693ea555d6363c8e56798df640489fa6b4f44`. The public GitHub mirror identifies
that same commit as “Quick hotfix for retries”, dated 2023-07-14, and states
that development takes place on SourceHut. SourceHut's log and commit pages
returned HTTP 418 to the available read-only clients, so this review does not
claim branch-wide history coverage beyond the default head.

Disposition: no default-head commit in the 2026-10-16 through 2026-10-24 audit
window was observed; no source port selected. The current-patch CSV's exact
receipt-to-head join was not recalculated, so the last verified global count
remains 47/53 refs, not a new completion count.

## Qualification and scope

No product source, tests, changelogs, deployment, matrix CSV, or PieFed row 635
receipt changed in this review. No test or build was run because no executable
code changed. These dispositions close only the two findings above, not the
remaining current-patch matrix audit.
