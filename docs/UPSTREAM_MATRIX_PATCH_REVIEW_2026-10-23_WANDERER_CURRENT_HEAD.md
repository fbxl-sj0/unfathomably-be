# Wanderer current-head patch review

- Reviewed upstream head: `open-wanderer/wanderer@decc55787ba063216bc5068bc1c525c8c0dfd826` (`chore: sync v0.21.1 into dev (#1428)`, 2026-10-22).
- Review scope: security-relevant changes referenced by the v0.21.1 release sync and their closest Unfathomably BE/FE counterparts. This is a scoped behavior review, not a full audit of Wanderer or every native-world input.

## Dispositions

- PR #1319, prevent changing immutable owner and target fields: no new backend patch identified. The existing native-object update path uses workflow-specific field allowlists and ownership checks. The already-existing `native_update_authority_contract_test.exs` covers cross-account ownership spoofing, non-string or unresolved owners, immutable identifiers, and accepted actor aliases. This is an analogous control, not a claim that PocketBase collection rules map one-to-one to ActivityPub.
- PR #1320, sanitize rich text on all write paths: no demonstrated gap in the reviewed ActivityPub content paths. Article/Note normalization filters HTML; the Markdown regression test proves script elements are removed from rendered content, and actor HTML is sanitized for ActivityPub actor rendering. No blanket migration or second sanitizer was added without identifying a native-world rich-HTML persistence path that bypasses these controls. This disposition does not certify every rich-text field in the application.
- PR #1318, stored XSS in combobox suggestions: no equivalent HTML suggestion sink was found in the FE sink inventory. The inspected `dangerouslySetInnerHTML` uses are announcement/chat/status markup, profile/about content, and history comparison, not suggestion labels. No HTML rendering was introduced for suggestions.
- PR #1348, do not federate comments on private trails and purge their prior public activities: no direct port. ActivityPub private replies are deliberately recipient-scoped, while private group replies do not inherit the public group audience from their parent. Existing tests cover direct-recipient delivery and preservation of private, direct, local, and unlisted parent visibility. Deleting all federated private replies would change ActivityPub's supported private-message semantics and is not equivalent to private-trail ACL enforcement.
- PR #1421, forward visitor IP through a trusted proxy to PocketBase: no source port. This depends on explicit reverse-proxy trust and direct-backend network restrictions; forwarding arbitrary client headers would be unsafe and does not solve a demonstrated BE issue.
- The v0.21.1 photo-lightbox browser-history adjustment is application-specific; no corresponding failure was established in the current FE work.

## Evidence and limits

- Canonical BE `article_note_page_validator.ex` sanitizes rendered ActivityPub content; its Markdown regression tests cover hostile source markup.
- Canonical BE `user_view.ex` applies `User.sanitize_html/1` before rendering ActivityPub actor data.
- Canonical BE `private_reply_audience_test.exs` checks recipient-only direct replies and rejects inherited group/bystander audiences; `group_reply_visibility_test.exs` checks restricted-parent visibility across request key/value forms.
- Canonical FE `dangerouslySetInnerHTML` inventory showed no use in combobox or autocomplete suggestion rendering. This is a focused sink check, not a complete frontend security audit.
- No BE/FE product source changed for this review. No tests, build, deployment, or live-service checks were run for this upstream candidate.
- This exact upstream SHA is recorded as reviewed, but no matrix lane or aggregate commit count is closed here because no predecessor-head join was performed.

<!-- end of Wanderer current-head patch review -->
