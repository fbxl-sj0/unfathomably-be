# Native input and signed-activity comparison

This is a scoped implementation checkpoint, not a release or deployment claim.

## Input workflow

Funkwhale `6a7835ff6b848d99fb69f0cdb7e99d2a89029bff` repairs its input
fade and prefix clipping. Our input has no such fade. The useful native lesson
is to preserve readable text around actual adornments rather than imitate its
Vue styling. The retained Sharkey affix-layout comparison also applies here.

The native field previously used fixed prefix and suffix padding and physical
left edges. It now measures adornment border boxes, reserves a text gap, and
uses logical edges in the field's own direction. Resize observers are limited
to adorned fields and disconnected on unmount. Existing colors, borders,
themes, caller styles and password visibility behavior remain in place.

Disabled password fields also disable their visibility button. This is normal
disabled-control behavior, not a claim that disabled inputs protect secrets.

Fourteen new component cases cover measurement, resizing, hidden/invalid
dimensions, observer cleanup, RTL transitions, style preservation and password
controls. DOM measurement fixtures do not replace real-browser geometry tests.
The remaining native select-arrow comparison and browser qualification stay
open; the entire Sharkey comparison is not closed by this input repair.

## Signed activity boundary

Gancio `e91646cea00c3a2e8a6b08b39973eb69bb5ddff8` makes verified signer/key
context explicit and adds adversarial activity tests. We preserve our broader
public-federation policy instead of copying its trusted/followed-actor rules.

Thirteen new tests pass real RSA signatures through the request-body digest
reader, signature verifier and signer-to-actor mapping. Create, Update, Delete,
Follow and Undo must bind their payload actor to the verified key owner. Other
cases cover an altered body with its original wire digest, an embedded actor,
and an untrusted payload `actor_id`. Existing key-resolution and independent
data-integrity-proof controls are included in focused qualification.

These tests strengthen an existing authentication boundary. They do not claim
a newly discovered production exploit, complete downstream authorization,
action idempotence, delivery, or implementation of all Gancio activity policy.
Those retained comparison obligations remain open.

## Exact proxy comparison

Funkwhale `38d3679aefe45efb68adf97831fb0ea3d1675663` adds Docker's DNS resolver
to its variable S3/Subsonic nginx proxy. Our shipped nginx sample uses the
static `phoenix` backend, not that variable object-storage proxy. This exact
template patch has no native counterpart. Custom operator nginx configurations
and general remote S3 availability are not covered by this disposition.

The other two pinned Funkwhale UI primaries retain their native comparison
obligations. No about-page or split-button equivalence is claimed here.

## Qualification and resources

Evidence is retained under the `native-083` checkpoint in the audit state.
Focused results and exact source hashes are recorded there. Consolidated strict
qualification, dependency/vendor security checks, matrix testing, HA rollout
and ten-minute browser/backend-log soaks remain required.

Qualification reuses the existing private QA source, dependency, build and
PostgreSQL trees in a loopback-only network namespace. Only changed-file
preimages and small test packages are created. There are no production test
posts, social actions, database copies, full-source backups or new build trees.
