# Forgejo experimental lane review, 2026-10-19

## Source and current-week activity

The official Codeberg API reports branch `forgejo` at
[`a91d1722febd8833bb5e77fae91265a65eba82fb`](https://codeberg.org/forgejo/forgejo/commit/a91d1722febd8833bb5e77fae91265a65eba82fb),
dated 2026-10-19. The API returned 50 commits in the 2026-10-12 through
2026-10-19 window. The ActivityPub route-path history has one current-week
change, [`0021dff6582fdc0f9b2800056eeef14f722dbff3`](https://codeberg.org/forgejo/forgejo/commit/0021dff6582fdc0f9b2800056eeef14f722dbff3),
which converts existing Go tests to `testify`; it changes no federation
behavior.

## Behavior-bearing patch dispositions

- [`a91d1722febd8833bb5e77fae91265a65eba82fb`](https://codeberg.org/forgejo/forgejo/commit/a91d1722febd8833bb5e77fae91265a65eba82fb)
  redirects a request without an active 2FA session to the login page instead
  of returning an internal error. This is a Forgejo browser-auth flow and has
  no corresponding BE or FE path to port.
- [`b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae`](https://codeberg.org/forgejo/forgejo/commit/b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae)
  lets `git push --mirror` ignore deletion attempts for Forgejo PR refs while
  still rejecting unauthorized deletion. This is Git-ref mirror behavior, not
  ActivityPub Delete handling.
- [`7cc0c01bd16a5044eeb9dfd525e819f7a1d52c8a`](https://codeberg.org/forgejo/forgejo/commit/7cc0c01bd16a5044eeb9dfd525e819f7a1d52c8a)
  changes generated Git instructions from double-quoted to single-quoted
  branch and repository names, preventing shell command substitution on
  copy/paste. A bounded search of local BE and FE source found no generated
  `git fetch`, `git checkout`, or `git pull` instructions, so there is no
  equivalent dynamic shell string to repair.
- [`a2cc0a04105f62f3d7e42af883a917fd1b1f2428`](https://codeberg.org/forgejo/forgejo/commit/a2cc0a04105f62f3d7e42af883a917fd1b1f2428)
  addresses tag-only repositories with no default branch and avoids a branch
  list `nil` response. This is Forgejo repository browsing; Unfathomably does
  not expose a Git repository/tag view.
- [`169ea1d9917b2b1a7363d7cfb81d216881f37993`](https://codeberg.org/forgejo/forgejo/commit/169ea1d9917b2b1a7363d7cfb81d216881f37993)
  is an older privacy fix: Forgejo's sequential activity endpoint now hides
  actions made private by the activity, repository, repository owner, or
  activity author. The local `/activities/:uuid` HTML route requires
  `Visibility.is_public?/1`; its ActivityPub JSON path requires
  `Visibility.visible_for_user?/2`. Existing OStatus controller tests assert
  private activities return 404. No equivalent sequential-ID disclosure was
  found, so no duplicate privacy guard was added.
- [`420621d2d4210af4707569544856c56cc08c4757`](https://codeberg.org/forgejo/forgejo/commit/420621d2d4210af4707569544856c56cc08c4757)
  unifies Forgejo's user- and instance-signed ActivityPub request verification.
  Unfathomably already resolves supported HTTP-signature key owners and applies
  its inbox policy; Forgejo's API-route signature middleware is not a matching
  local gap.

The current-week summaries also include a Forgejo-specific GitHub media-type
parameter fix. Codeberg rate-limited its patch endpoint while that diff was
being fetched, so it is retained as screened but not counted as patch-reviewed.

## Result and boundary

The current-week ActivityPub-path change is test-only. The selected UI, Git
mirror, and authentication patches do not map to local workflows. The older
privacy and signature lessons are already covered by local visibility and
signature checks. No product source change was justified; this experimental
lane does not advance the reconciled matrix-head numerator by itself.
