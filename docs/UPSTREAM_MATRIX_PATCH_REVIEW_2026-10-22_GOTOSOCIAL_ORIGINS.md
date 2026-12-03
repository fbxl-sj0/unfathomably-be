# Matrix head review: GoToSocial dereference origins

- Repository: `superseriousbusiness/gotosocial`
- Head reviewed: `311cecaeb6e302509c847d20e21185a7ec41d28d`
- Upstream commit: [Ensure relevant URIs all on same host when dereffing statuses + accounts](https://codeberg.org/superseriousbusiness/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d)
- Patch scope: account dereference, status dereference, and a new IDNA-aware `SameHost` helper.

## What changed

The account path retains the initially requested URI and checks it alongside the final account ID and advertised URLs. The status path checks the final object URI and `attributedTo` references together, then checks the author and canonical object URI. Host comparisons normalize IDNs before comparing.

## Unfathomably disposition

The core origin-binding protection is already present. `Pleroma.Object.Containment` compares HTTP scheme, IDNA-normalized DNS host, and effective port, and `contain_origin/2` binds the selected actor identity to the object ID. Remote fetch also applies containment and rejects an object identifier that does not match the requested resource.

No blanket `SameHost` port selected. Our ActivityPub compatibility includes group, co-authored, proxy, and multi-actor objects where every advertised attribution URL cannot safely be required to share one host. Narrower checks would need a concrete malformed-object case and fixtures proving legitimate group attribution remains accepted.

No source, changelog, build, lint, test, or deployment change was made for this commit.
