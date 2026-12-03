# Upstream matrix patch review: Castling.club

Date: 2026-10-19

## Progress accounting

- Refreshed source heads: 25 of 52 behavior lanes; 27 remain.
- This is a focused current-head and 2026-history pass, not a complete
  all-time review of Castling.club.
- No BE or FE source change was justified by the reviewed changes. This is an
  audit record, not a product changelog entry.

## Source and reviewed history

The matrix source is
[stephank/castling.club](https://github.com/stephank/castling.club). The current
head observed was merge commit
[`9425d14be5c78941fbb4d5efecda6ee4dff34eb9`](https://github.com/stephank/castling.club/commit/9425d14be5c78941fbb4d5efecda6ee4dff34eb9),
dated 2026-06-09. The ten newest history entries were screened through
2026-01-04. The reviewed changes were predominantly dependency and build
maintenance:

- [`68ae19a97f116f93e903f5d68a03b4dd71703275`](https://github.com/stephank/castling.club/commit/68ae19a97f116f93e903f5d68a03b4dd71703275)
  upgrades EJS, UUID, TypeScript, and related packages, and adds npm's
  seven-day minimum release age setting.
- [`713fd97932facdcec91a5fa5c5d61cd64175aa9c`](https://github.com/stephank/castling.club/commit/713fd97932facdcec91a5fa5c5d61cd64175aa9c)
  refreshes the dependency lock data.
- [`007ffdcb4ba57a8003e6a3505621b84cc3efd578`](https://github.com/stephank/castling.club/commit/007ffdcb4ba57a8003e6a3505621b84cc3efd578)
  moves the test runner to the Mocha 12 prerelease line.
- [`6b139a34f147eea5410fdeeba76411a7edd5f442`](https://github.com/stephank/castling.club/commit/6b139a34f147eea5410fdeeba76411a7edd5f442)
  upgrades JSON-LD and adapts blank-node handling to the new library behavior.
- [`3a56dea3be5a71866e86adabefac47a0e67c729f`](https://github.com/stephank/castling.club/commit/3a56dea3be5a71866e86adabefac47a0e67c729f)
  migrates build and test plumbing from Yarn to npm/Nix.

No new 2026 chess-game or ActivityPub behavior was found in this head window.
The dependency changes are not directly portable to the Elixir BE. The npm
minimum-release-age setting is a useful supply-chain control to evaluate for
the FE only after confirming its package manager and supported npm version; it
was not applied speculatively.

## Workflow observation

Castling.club's native flow is a challenge to `@king@castling.club` mentioning
an opponent, followed by replies whose text begins with a move in standard
algebraic notation. The service accepts any ActivityPub-compatible
microblogging client, so the game lives in ordinary federated posts and
replies. The [official workflow](https://castling.club/) is simple to discover,
but still assumes users know chess notation. This reinforces a separate FE
product requirement: an interactive board should translate legal square
selections into the move text expected by the remote service. That UI work is
not a commit to port from the 2026 source history reviewed here.

## Disposition

No code was changed. The upstream history contributes a candidate npm
publication-age safeguard for later FE tooling review, but no confirmed
Unfathomably defect or direct federation patch. This lane's current-head review
is counted; the distinct UI workflow requirement remains open and should not be
confused with commit-audit completion.
