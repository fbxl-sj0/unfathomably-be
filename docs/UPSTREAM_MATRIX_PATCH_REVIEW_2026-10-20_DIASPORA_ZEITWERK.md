# Diaspora current-head review: Zeitwerk migration

## Upstream patch

- Repository: `diaspora/diaspora`
- Commit: `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5`
- Subject: merge of PR #8481, `Migrate to Zeitwerk autoloader`
- Source: https://github.com/diaspora/diaspora/commit/f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5

GitHub reports 209 changed files, 1,294 additions, and 1,336 deletions. The
review covered all three pages of the changed-file inventory and representative
controller, model, worker, configuration, exception, and federation patches.
Most changes move Sidekiq workers out of nested `Workers::*` namespaces into
Zeitwerk-compatible `*Worker` constants, update references/specs, and group
Diaspora exceptions and federation classes under explicit namespaces. The
application config opts into the railties it uses and removes the classic
autoloader setting. One retraction method changes a Ruby positional option to a
keyword argument while preserving the same default behavior.

## Local comparison and disposition

This is a Rails/Zeitwerk and Sidekiq class-loading migration. The Elixir/OTP
backend does not use Rails autoloading or discover Sidekiq worker constants;
its application modules and Oban workers are compiled and registered through
the BEAM application. The inspected federation-facing changes preserve the
same retraction and entity-mapping behavior and do not alter the Diaspora wire
format. No transferable runtime fix was found for this backend or frontend.

Disposition: reviewed, no port. This closes the Diaspora current-head SHA only;
it does not close the broader Diaspora compatibility lane or any historical
commit window. No local source change, test, build, or deployment was needed.

## Matrix count update

The previous current-head checkpoint was 14/51 fully reviewed, with Diaspora
recorded as partial. With this exact head review, the working count is now
15/51, leaving 36 current heads for patch-level review. Source-head joins,
behavior qualification, the historical commit-window receipt join, Mastodon
windows, and the API/UI candidate ledger remain separate and are not reduced
by this disposition.
