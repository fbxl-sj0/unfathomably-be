<!--
Project: Unfathomably peer commit audit
File: UPSTREAM_MATRIX_CAPTCHA_BSD_2026-10-01.md
Purpose: Record the Pleroma captcha/toolchain batch and its qualification limits.
Responsibilities: Exact commit identities, local adaptations and remaining gaps.
Does not treat Linux tests as BSD execution or address tests as transport proof.
-->
# Captcha and installation guidance audit

Window: inclusive 2026-09-22T13:59:07Z to exclusive 2026-10-01T00:00:00Z,
using committer dates. The complete 53-source matrix goal remains unfinished.

## Pleroma commits

Merge and source commits below share implementations. Ten reviewed commits
do not mean ten independent features or fixes.

| Full SHA | Reviewed change | Local disposition |
| --- | --- | --- |
| `cfeca7f7afeeb6f2e0393d41af7cd28050fbb72e` | Captcha dependency update, merge | Upgrade to locked 1.0.4 and qualify native generation |
| `9c76e0686a017ba465a5b61ce18447a04f517dc9` | Captcha dependency update | Same shared dependency change |
| `1afc2364682d13e962789fe69619ff9cdc68015c` | OpenBSD resource guidance, merge | Adapt data-size and capability-database guidance |
| `62d4258d7994e8ebdffb8befea290cc71082906d` | Rebuild login-class capabilities | Document `cap_mkdb /etc/login.conf` and new-session/restart requirements |
| `4515f9139c64d04eef57ece6783b24f8547d97e6` | OpenBSD data-size limit | Adopt 4096M process limit, not a promised memory allocation |
| `5a4cffbb62b55b946ba87266669e5df9f98dc16d` | Newer-runtime installation guidance, merge | Add focused pinned-runtime guide and update shared requirements |
| `62b6a24d5dcc9a371bb4881d88e7d2b636e79c22` | Guide heading placement | Use a focused guide linked from the shared dependency include |
| `0061f62355145e764ec539424541a2f2386aac5d` | Prefer supported OS upgrade | Prefer matching distro packages or OS upgrade before alternate toolchains |
| `775ae5d50493540d2b16f20428a9bed416400eff` | Runtime and dependency rebuild guidance | Preserve locks, service PATH and rollback; rebuild native dependencies |
| `f61cf55676bf011a0bfb8a203aa0fafacfb2dfed` | Base newer-runtime guide | Point to the maintained source-install wrapper rather than duplicating unverified toolchain commands |

The [captcha 1.0.4 release](https://hex.pm/packages/pleroma_captcha/1.0.4)
is resolved by Mix. The release lock is generated, not assembled by copying
checksums. Other locked dependency entries must remain unchanged.

The local qualified runtime remains Erlang 29.0.2 and Elixir 1.20.1-otp-29.
Do not copy upstream constraints that exclude this already-qualified runtime.
Actual BSD installation and native-library execution are not verified here.
The OpenBSD guide identifies its historical layout and this limitation.

## Additional defects found while qualifying

The provider advertised `data:image/png` for actual GIF89a generator bytes.
Both dependency versions 1.0.3 and 1.0.4 emitted GIF bytes in the isolated
Linux checks. The provider now advertises GIF and its regression test decodes
the data URL and checks the real signature, not just the declared media type.

Identical blank or non-string values previously passed the native callback's
answer comparison. Only nonempty matching binary answers now pass. This is
an internal contract improvement, not a demonstrated registration bypass:
the outer captcha wrapper still owns token binding, expiry and authorization.

Both defects reproduce against the original provider, including with the
upgraded generator. Failed preliminary tests and gate attempts are retained.

## Existing outbound-address boundary

WriteFreely commit `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89` prompted
additional tests for NAT64, 6to4 and Teredo addresses. Existing policy already
denies these transition ranges, including public embedded IPv4 addresses;
ordinary public IPv6 remains accepted. No runtime address-policy change is
claimed by this batch.

The broader adapter/proxy dial and redirect enforcement assessment remains
open. These unit tests alone do not close that SSRF finding or prove every
transport's DNS-rebinding resistance.

## Qualification and rollout contract

- Isolated `pleroma_discovery_test` database guard passed; no production writes.
- Original corrected regressions: 11 of 13 passed, two expected defect failures.
- Repaired captcha, HTTP and Gun suites: 70 passed, including erratic cases.
- Formatting and warnings-as-errors compilation passed.
- All 70 configured Credo checks passed on the three runtime/regression files.
- Four-file strict lint retained eight original `mix.exs` findings: two warnings
  and six refactoring findings, with identical before/after evidence and no new
  findings. This is not a full-repository or four-file clean-lint claim.
- Remaining mix-file lint debt belongs in final qualification, not a suppressed
  check or an assertion that this whole matrix goal is complete.
- Roll out one immutable artifact to B then A, with source and native-library
  snapshots, drained traffic and post-restart readiness checks.
- Keep the 1939-file frontend artifact, media, operator configuration and
  primary/standby database roles unchanged.

Durable qualification and deployment evidence is retained under the operator
checkpoint `unfathomably-matrix-captcha-bsd-20261001`. The public source ledger
records per-commit dispositions separately from metadata/capture counts.

<!-- end of UPSTREAM_MATRIX_CAPTCHA_BSD_2026-10-01.md -->
