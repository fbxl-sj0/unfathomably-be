# Upstream Matrix Patch Review, 2026-10-19, Batch 10

This batch resumes the matrix audit from the preserved checkpoint. It records
platform-specific findings and candidate safeguards; it does not change the
overall matrix denominator or claim the audit is complete.

## Betula

- Reviewed the 2026-10-08 head `a142636106f04545247512fe9b20d24fda050d0e` and
  recent bookmark-related commits, including
  `57c28475d5e799c9829e59ce965e881e56906ae1`.
- The direct-link change removes an intermediate redirect from bookmarked URLs.
  No matching redirect/tracking behavior was established in Unfathomably's
  bookmark workflow, so there is no safe code port identified.
- The page-specific bookmark count/pagination change is Betula/Go-specific.
  Unfathomably already has paged list and source APIs; no matching defect was
  demonstrated in its book workflow.
- FEP-4772, “Representing bookmarks,” is still a draft. Its Note/Link/tag
  conventions are useful to monitor, but they are not treated as a stable
  interoperability contract in this batch.

## Wanderer

- The official federation documentation describes trails as ActivityPub Notes
  with `name`, Image and GPX Document attachments, `location` Place data,
  route-specific tags, and `inReplyTo` relationships for comments and summit
  logs.
- Existing Unfathomably source already includes GPX route metadata parsing and
  backend route-preview coverage. No duplicate route parser was added.
- Wanderer issue #1100 documents a self-delivery cycle: local follower inboxes
  receive a local author's Update, an update hook republishes it, and feed rows
  duplicate. The issue is marked fixed for a pending patch, but no linked
  implementation commit was identified in the reviewed issue page.
- This is a useful qualification invariant for our local delivery matrix:
  publishing or updating an object with local followers must terminate and
  produce one feed/stream event per activity; duplicate delivery must remain
  idempotent. The report alone does not prove that Unfathomably shares this
  defect, so no production behavior was changed.

## BookWyrm and Friendica

- BookWyrm's federation guide documents long reviews as ActivityPub `Article`
  objects, distinct from ordinary `Note` updates.
- BookWyrm issue #4072 reports that Friendica followers may not receive these
  review Articles unless explicitly mentioned. BookWyrm maintainers point to
  Friendica's handling of Article objects; replacing Articles with Notes
  without a peer test could lose long-form semantics.
- Add a cross-platform qualification case for a BookWyrm Article sent to a
  normal Friendica follower, with and without an explicit mention, and compare
  it with a Note. No speculative conversion or mention was added.
- BookWyrm PR #4084 changes Anubis POST handling to preserve book-creation
  forms through the anti-bot challenge. This is deployment-specific and does
  not transfer to Unfathomably's federation implementation.

## Non-repository matrix entries

- CPub's own documentation says the project is discontinued and its continued
  work moved to XMPP. It has no current commit stream to port.
- FediGroups is a hosted group-sharing bot/service, not an independently
  maintained source repository in this audit. Its behavior belongs in live
  compatibility qualification rather than a source-commit review.

## Disposition

- No source change was justified by this batch. Existing GPX support is present;
  the other findings are either draft protocol conventions, receiver-specific
  behavior, or an architectural risk without evidence of the same local defect.
- The matrix remains in progress. The saved dump is preserved, protected
  migration controls remain untouched, and no deployment or qualification
  result is implied by this audit note.

## Sources

- Betula: https://github.com/bouncepaw/betula
- FEP-4772 draft: https://fediverse.codeberg.page/fep/fep/4772/
- Wanderer federation guide: https://wanderer.to/develop/federation
- Wanderer issue #1100: https://github.com/open-wanderer/wanderer/issues/1100
- BookWyrm federation guide: https://github.com/bookwyrm-social/bookwyrm/blob/main/FEDERATION.md
- BookWyrm issue #4072: https://github.com/bookwyrm-social/bookwyrm/issues/4072
- BookWyrm PR #4084: https://github.com/bookwyrm-social/bookwyrm/pull/4084
- CPub documentation: https://github.com/openEngiadina/cpub/blob/develop/docs/cpub.md
- FediGroups help: https://about.fedigroups.social/help
