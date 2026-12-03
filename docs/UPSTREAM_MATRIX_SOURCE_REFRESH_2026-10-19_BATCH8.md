# Upstream matrix source refresh, 2026-10-19, batch 8

## WordPress ActivityPub

Official commit feed: `https://github.com/Automattic/wordpress-activitypub/commits/trunk.atom`

- `aa65a64a683a4b97899fdf110d9d92d7ab16f099` skips unusable remote post
  attachments while preserving valid siblings. No new port was needed:
  `ArticleNotePageValidator.fix_attachments/1` filters each optional media item
  through its own validator, bounds the candidate and retained-media counts,
  and preserves bounded overflow as links.
- `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` fixes WordPress block-aware
  post-summary generation around the `more` marker and Details blocks. This is
  WordPress rendering behavior with no matching local summary-generation path.
- `1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76` adds IDN WebFinger handles. The
  local WebFinger implementation already converts configured domains to their
  ASCII form and handles Unicode nicknames; existing regression tests cover
  Unicode nicknames, IDN domains, and IDNA search input.
- `b9ba47b1b02981ab885d4e9994ae502637523cbe` requires a feature-request
  collection to belong to its requester before accepting. The local FEP-7aa9
  implementation already fetches the collection and checks its exact ID and
  sole `attributedTo` actor before creating an authorization. Controller tests
  cover a mismatched collection owner and request-ID origin.

## BookWyrm

Official commit feed: `https://github.com/bookwyrm-social/bookwyrm/commits/main.atom`

- `981975e4f93f0af4c2e34cd979234437239bc6e1` (merged by
  `fad15e4baccadc44582d13c6042fbdfb4499e452`) guards suggestion/list rendering
  when a Work has no default Edition and avoids exposing shelf actions without
  a book object. The local catalogue models Works and Editions separately,
  returns an empty editions collection where appropriate, and contains no
  `default_edition` dereference; there is no direct patch to port from this
  model-specific fix.

## Sources not counted as reviewed

- Mobilizon's guessed GitHub branches returned 404, while the Framagit response
  was not an Atom feed. The correct canonical repository/feed still needs to
  be resolved before its commits are counted.
- Bonfire's current feed was reachable, but the newest subjects were opaque
  (`rel`, `up`); no commit patch was reviewed, so those entries remain pending.

## Verification boundary

The focused email formatter check passed. The new email regression test did
not reach assertions because compiling dependency `:gun` failed before test
loading: the PowerShell environment could not execute `uname`. No FE or live
server change was made in this batch.
