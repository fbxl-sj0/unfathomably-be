# Upstream matrix audit delta, 2026-10-19 batch 2

## Scope

This continuation screened BookWyrm, Mobilizon, and NeoDB changes relevant to
federation, remote identity refresh, proxy handling, object visibility, and
world-specific workflows. Six BookWyrm pull requests were reviewed at patch
level (14 commits total), along with two NeoDB commits. NeoDB's 16-commit
webhook pull request was reviewed at design level, not as 16 individual
patches. Mobilizon review covered its 5.2.4 interoperability milestone and
FEP-8a8e issue, not every commit in that release.

## BookWyrm

- [#4097, forwarded client IP handling](https://github.com/bookwyrm-social/bookwyrm/pull/4097): its middleware selects the first `X-Forwarded-For` value. Do not copy that trust model. Unfathomably's `Pleroma.Web.Plugs.RemoteIp` only derives the client address behind configured trusted proxies and validates the forwarded chain; the remote-IP tests already cover that boundary.
- [#4101, signed-GET search exception](https://github.com/bookwyrm-social/bookwyrm/pull/4101): BookWyrm must leave its connector search paths available to unsigned clients. This is a route-specific product contract, not a reason to weaken authorized-fetch rules generally. No matching interoperability failure was established here.
- [#4054, exclude book-blocking users from a thread audience](https://github.com/bookwyrm-social/bookwyrm/pull/4054): this applies BookWyrm's per-work block relation across every book mentioned in a thread. Unfathomably has no equivalent work-block relation, so the query cannot be transplanted safely.
- [#4057, filter inactive followers/following](https://github.com/bookwyrm-social/bookwyrm/pull/4057): the local active-account relationship query already filters `is_active: true`; no source change is needed.
- [#4081, serialize export cleanup completion](https://github.com/bookwyrm-social/bookwyrm/pull/4081): BookWyrm protects a shared completion counter with a row lock and transaction. This is a useful pattern when several jobs mutate one counter, but no directly equivalent counter was identified in this pass, so no lock was added speculatively.
- [#4222, preserve last editor on book/series edits](https://github.com/bookwyrm-social/bookwyrm/pull/4222): this repairs provenance in BookWyrm's shared catalog forms. It has no ActivityPub field or local catalog-editing path to map onto directly.

## Mobilizon

- [5.2.4 interoperability milestone](https://framagit.org/kaihuri/mobilizon/-/milestones/76) and [issue #1669 on FEP-8a8e](https://framagit.org/kaihuri/mobilizon/-/issues/1669) identify two separate concerns: unknown Event extensions should not reject supported core data, and event visibility must account for actor type and Announce behavior.
- The first concern is already handled by `EventValidator`: it casts supported fields without rejecting unknown extension keys, converts top-level Event images to ordinary attachments, and ignores unusable location scaffolding. Existing tests cover an unknown extension field and a Mobilizon featured image (`event_handling_test.exs`). No patch is needed for that behavior.
- The actor-type/Announce visibility concern is not resolved by the validator tests reviewed here. It remains a distinct follow-up for the Mobilizon federation smoke lane; this batch does not claim it is fixed.

## NeoDB

- [Commit a945c3f, signed actor refresh during account migration](https://github.com/neodb-social/neodb/commit/a945c3fa09b6): the refresh now uses signed GET so peers requiring authenticated fetch can return migration aliases. Unfathomably's shared object fetcher already supports signed GET when configured and restricts relay-signer retry to the explicit failed-signature diagnostic. Existing tests cover signing and diagnostic classification. There is no new transport patch to port; an end-to-end migration-alias refresh regression would still strengthen coverage.
- [Commit 46d9c42, malformed podcast cursor](https://github.com/neodb-social/neodb/commit/46d9c4251f98): parse a timestamp cursor before giving it to the ORM, and fall back to page one on malformed input. A targeted search for direct `last`/cursor parameter-to-query use in BE web and worker modules found no equivalent pattern. This was a bounded search, not a blanket claim that every pagination path is safe.
- [PR #1805, per-application journal webhooks](https://github.com/neodb-social/neodb/pull/1805): useful security design for a future opt-in integration API: dispatch only after transaction commit, pin DNS-validated public addresses, scope each endpoint to a live token, cap registrations under a row lock, and disable persistent failing endpoints. This is not required for ActivityPub interoperability and no webhook surface was added in this audit.

## Result and boundaries

- No source change was justified by this batch. These are recorded dispositions, not a claim that all 2026 commits or all 52 federation lanes are complete.
- The prior incremental `DigestPlug` repair remains unqualified because the local Windows Mix test could not build its native dependency; no passing-test claim is made here.
- No changes were made to the working `pleroma` tree, FE, `.41`, HA nodes, guardians, supervisors, or migration controls.
- The existing `erl_crash.dump` was preserved untouched.
