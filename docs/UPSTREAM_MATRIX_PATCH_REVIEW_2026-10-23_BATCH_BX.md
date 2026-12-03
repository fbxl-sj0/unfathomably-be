# Current-patch follow-up: Discourse main advanced

The matrix inventory identifies `discourse/discourse`, branch `main`. The
official comparison from the previously reviewed head
`c1b8ed595344c4c1c33e090cc7ab0caf1a9d99ba` to current head
`97a5569ac79d2b97e848e0b376c6f1fb85e12227` reports two commits ahead and none
behind. A direct `ls-remote` of `refs/heads/main` returned the same current SHA.

## Commit dispositions

- [7a5682410c255d3335a2049281a4ea14d51ed3df](https://github.com/discourse/discourse/commit/7a5682410c255d3335a2049281a4ea14d51ed3df)
  fixes a real stored-XSS path in Discourse Chat's lazy-video collapser by
  escaping a provider-controlled title before inserting it into trusted HTML.
  The local FE review found no equivalent raw interpolation: chat markup is
  sanitized with DOMPurify, remote oEmbed is reduced to an isolated sandboxed
  frame, and card metadata is rendered as React content. No source change was
  justified by this patch.
- [97a5569ac79d2b97e848e0b376c6f1fb85e12227](https://github.com/discourse/discourse/commit/97a5569ac79d2b97e848e0b376c6f1fb85e12227)
  adds cards and viewer-scoped live presence for Discourse Live-room links in
  posts and chat. This depends on Discourse's own room directory and message
  bus; it is not an ActivityPub or other interoperable live-room protocol, and
  this project has no equivalent local room directory. No direct BE/FE port
  was made.

## Scope and status

- This follow-up closes only the new two-commit Discourse head delta. It does
  not reconcile the global current-head review numerator against all 52 lanes.
- No FE/BE runtime code, changelog, or production state changed in this
  follow-up. The BE IDN regression tests recorded in Batch BW remain
  unqualified because the local Windows test build stopped in a native
  dependency before ExUnit ran.
- The full 52-repository refresh at 2026-10-23T183604Z resolved all 53 ref
  rows. Subsequent follow-up compared the six recently advanced project heads;
  only Discourse had moved, and its exact two-commit delta is reviewed here.
