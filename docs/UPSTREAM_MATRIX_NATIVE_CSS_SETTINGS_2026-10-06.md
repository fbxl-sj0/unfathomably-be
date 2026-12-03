# Native CSS and settings checkpoint, 2026-10-06

This checkpoint follows the shared dependency and profile-workflow review.
It records changes to canonical `unfathomably-fe` source, not a deployed release.

## Animation source ownership

The small CSS fixture had no missing source locations, but processing the real
stylesheet with its JavaScript theme reproduced 13 source-less declarations.
They were animation keyframe properties. Vite checks declaration origins before
checking for URLs, so these properties triggered its asset-rewriter warning.

All nine native keyframe bodies now live in parsed CSS. The theme still owns
the existing animation references and timings. This fixes the producer rather
than suppressing the warning or assigning every imported declaration an
invented root filename. CSS plugins must retain meaningful origins, as also
discussed in [Tailwind's source-location issue](https://github.com/tailwindlabs/tailwindcss/issues/13591).

The regression pipeline exercises the installed Tailwind and Autoprefixer
plugins in development, and optimized Tailwind plus cssnano in production.
It requires a filename on every emitted declaration, no plugin warnings, and
correct resolution of a relative asset imported from a different directory.
It also checks all nine animation names and existing loader/modal properties.

## Settings capability lifecycle

Settings previously loaded MFA with an effect depending only on the dispatcher.
If security support arrived later through instance metadata, the effect did not
run again. The effect now depends on that capability. Tests cover a late grant,
an unchanged supported capability, revocation, and a subsequent grant.

## Private-message comparison boundary

The native notification filter labels ordinary mentions separately. Its chat
setting updates `accepts_chat_messages` and explicitly describes starting a
chat; it is not an ActivityPub unsolicited-private-mention policy switch.
Do not copy Mastodon's policy labels into that different permission control.
The full notification-policy renderer/API comparison remains open. The prior
direct-message confidentiality repair retains its checkpoint-128 proof.

## Completed evidence and remaining scope

Eight new cases in two exact required files pass without skips. Four changed
JavaScript/TypeScript owners and two stylesheet owners pass strict checks.
The initial JavaScript check was reused after a CSS-only formatting correction;
the completed tests were not rerun merely to generate another checkpoint.

Proof is retained in `native-129-scoped-qualification.json`, its manifest,
test report, strict/style logs, and the final source-owner index. The earlier
real stylesheet trace records the original failing producer.

This is a bounded candidate/import test, not a production application build,
complete browser startup/CSP check, or ten-minute page soak. Those global gates,
the fixture parse5 signal, retained peer comparisons, dependency/vendor security,
backend protocol/migration/cache qualification, and HA deployment remain open.

No app build, source clone, full backup, database copy, production test write,
or deployment was performed. Existing dependencies were reused. Two tiny
permanent CSS-test assets were added instead of another fixture/build tree.

<!-- end of UPSTREAM_MATRIX_NATIVE_CSS_SETTINGS_2026-10-06.md -->
