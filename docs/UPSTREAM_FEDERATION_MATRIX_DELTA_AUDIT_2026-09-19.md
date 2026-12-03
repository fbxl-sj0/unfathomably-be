# Upstream federation matrix delta audit, 2026-09-19

## Scope

This checkpoint compares the current Unfathomably compatibility matrix with
the repository heads recorded after the 2026-09-09 audit. It is a
candidate-driven review of commits that can affect federation correctness,
security, interoperability, media handling, discovery, and specialized user
workflows.

- Source units probed: 53 of 53
- Unchanged source units: 20
- Changed source units: 33
- New commit subjects screened: 3,658
- Ranked candidates reviewed: 1,722
- Additional same-day head commits reviewed after reconciliation: 24

The machine-readable head, commit, path, and ranking ledgers are retained in
the Codex continuity state under `unfathomably-matrix-audit-20260919`.

## Accepted changes

| Source lesson | Unfathomably change |
| --- | --- |
| NodeBB rejects ambiguous WebFinger authorities before discovery | Reject path, query, fragment, and userinfo syntax in fallback WebFinger domains while retaining explicit ports and bracketed IPv6 support. |
| Lemmy and PieFed bound public feed work | Add a dedicated feed rate limit and clamp requested feed sizes to 1 through 100 items. |
| PieFed corrects RSS channel and self-link semantics | Link account and tag channels to their human pages, add a tag RSS self link, and omit unknown enclosure lengths. |
| WAFRN tolerates partial AT Protocol media failure | Publish successfully uploaded images, expose failed selected media as fallback links, and retry if all selected uploads fail. |
| Fedify implements FEP-22cd translation metadata | Preserve translation metadata and conditionally emit the FEP context without treating translator identifiers as trusted actors. |
| Iceshrimp.NET includes polls in status translation | Translate bounded poll options and return them in the Mastodon-compatible translation response. |
| Forgejo proves multiple verification keys explicitly | Add a regression proving that a valid non-first current ActivityPub key verifies after an invalid first key, guarding multi-key actors and key rotation against collection-handling regressions. |

## Reviewed dispositions

| Project | New commits | Disposition |
| --- | ---: | --- |
| Bonfire | 36 | ValueFlows changes are workflow-specific; the late localization source-reference regeneration and lockfile refresh do not alter federation behavior. Existing bounded extension preservation remains the correct interoperability boundary. |
| BookWyrm | 200 | Repeated RSA import and login throttling lessons are already covered by one-import-per-publication signing and existing authentication limits. |
| Discourse | 313 | Reviewed ActivityPub and security candidates were application-specific or already covered by signed-fetch and validation controls. |
| dokieli | 48 | Progressive search and offline authoring work is editor-local and does not transfer to the current federated object pipeline. |
| Flohmarkt | 2 | The relevant undefined-variable fix is platform-local. Marketplace object support is unaffected. |
| Forgejo | 86 | Adapted the late multi-key-verifier lesson as ActivityPub regression coverage. Writable INI loading, issue attachment layout, dependency updates, and repository changes do not alter the monitored experimental ForgeFed protocol surface. |
| Funkwhale | 17 | Alternate-link recursion, privacy, reachability, and feed failure handling are already bounded more strictly by one-hop discovery and public-only fetches. |
| Gancio | 20 | Numeric query coercion is already handled by OpenAPI casting; public feed bounds are strengthened in this pass. |
| GoToSocial | 2 | No transferable protocol behavior changed in this delta. |
| Hubzilla | 1 | The signup guard is platform-local. |
| Iceshrimp JavaScript | 2 | The CBOR import change is platform-local. |
| Lemmy | 13 | Accepted the feed resource-control lesson. Same-origin inbox/outbox restrictions were not copied because Unfathomably intentionally supports compatibility endpoints behind public-only transport controls. |
| Manyfold | 168 | Render-then-sanitize Markdown and fail-closed OAuth lessons are already covered by the HTML scrubber and explicit scope/action plugs. |
| Mastodon | 108 | HEIC, HEIF, and AVIF emergency disabling is inapplicable because Unfathomably does not advertise those formats as supported. Empty reply previews remain a frontend presentation concern. |
| Mbin | 15 | Signature boolean, private embed, content overflow, and database maintenance lessons are already covered by strict signature results, public-only fetches, bounded fields, and the janitor. |
| Misskey | 8 | Ranged-media content-length handling is already covered by the range-aware reverse proxy implementation. |
| Mitra | 8 | Private related-object and outbox completeness fixes are already covered by viewer-aware quote visibility and visibility-filtered collections. |
| NeoDB | 57 | Digest diagnostics reinforce the existing rule that signatures must bind a verified Digest or Content-Digest before payload acceptance. Late MusicBrainz failure classification already matches the bounded provider-error path; generic cover responses are content-sniffed by the media proxy; playable audio attachments and recent source items are already rendered locally. |
| NodeBB | 389 | Accepted strict WebFinger authority parsing. Late registration-queue and custom-field refactors are application-local. Cache poisoning through claimed aliases is inapplicable because those aliases are not cached as canonical identities. |
| Nostr NIPs | 2 | Payment ambiguity changes do not apply because Unfathomably does not publish a local payment implementation. |
| Owncast | 44 | SSE, route, and statistics changes are service-local; stream lifecycle metadata remains compatible. |
| PeerTube | 52 | Redis resilience and dependency changes are service-local; no ActivityPub wire regression was identified. |
| PieFed | 41 | Accepted bounded feed requests and corrected RSS channel/self-link semantics. Existing feeds already expose categories, enclosures, Media RSS, and reply threading. |
| Pixelfed | 1,762 | Key-document poisoning, media SSRF, Unlike ordering, and thread candidates are already covered by actor-bound keys, public-only media fetching, authorized queue cleanup, and context repair. |
| Sharkey | 6 | Poll voter privacy is already preserved by stripping incoming voter lists and exposing aggregate counts only. |
| snac2 | 33 | Muted-word, blocked-tag, and notification semantics are already represented by filters and visibility checks. |
| WAFRN | 93 | Accepted partial AT Protocol media resilience. Identity merge protections remain stronger locally through dedicated identities and unique constraints. |
| WordPress ActivityPub | 33 | Language propagation and Move validation are already covered by the language pipeline and alias-validated, follower-addressed Move publication. |
| Fedify | 59 | Accepted conditional FEP-22cd context emission and retained translator metadata as untrusted extension data. |
| Ghost ActivityPub | 4 | Dependency and CI-only changes require no protocol adaptation. |
| Hollo | 8 | Reply query coalescing is already approximated by one-query pagination and short public response caching without caching authenticated visibility results. |
| Loops | 19 | No transferable federation behavior changed in this delta. |
| Iceshrimp.NET | 9 | Accepted translated poll option support. |

## Security decisions

Unfathomably does not dereference FEP-22cd translator identifiers merely
because they appear in embedded metadata. Translator credit does not grant
update authority. Public feed limits are separate from interactive timeline
limits. WebFinger normalization preserves valid explicit ports and bracketed
IPv6 authorities while rejecting syntax that can redirect the fallback path.
Multi-key signature validation walks immutable parsed key lists and now has a
regression in which only the second current actor key can verify the request.

## Same-day head reconciliation

All 53 official branch heads were queried again after the first review. Forty-
nine still matched the recorded checkpoint. The remaining four advanced by 24
commits and were reviewed through isolated no-checkout repositories so existing
peer-audit worktrees were not modified.

| Project | Final head | Additional commits | Result |
| --- | --- | ---: | --- |
| Bonfire | `ac3c515fcd7cc5d00249acdec73d6b5ab9486233` | 2 | Localization references and lockfile-only changes; no adaptation. |
| Forgejo | `82de9c827343e679ae0c77c2214040eba165d017` | 11 | Added the multi-key ActivityPub regression; remaining changes are Forgejo-local or dependency maintenance. |
| NeoDB | `8ba839cc1d1f0f3b1bc19b87fe684bcaf55fab28` | 7 | Existing provider-error, media sniffing, and playable-audio paths cover the transferable lessons. |
| NodeBB | `eb0f0ecab4bfbbe21c7116f48b49f03dbab9596a` | 4 | Registration moderation and custom-profile-field refactors are NodeBB-local. |

## Resume point

The next delta audit should compare each matrix checkout against the final
heads recorded on 2026-09-19, including the reconciled heads above, and should
not rescreen commits already represented by this checkpoint.
