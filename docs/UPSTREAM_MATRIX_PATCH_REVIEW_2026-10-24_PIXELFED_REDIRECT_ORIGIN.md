# Pixelfed redirect origin normalization

Date: 2026-10-24

Primary: Pixelfed commit `e7c244684ef261b05c230e11dc8619770d86343a`,
"Normalize origin host from validated hop for header forwarding".

Primary diff SHA256: `2217f7422b8a666e57151fa1c319c3445247161a415f43bdc6eec3bbf54a3122`.

## Finding

Tesla 1.21.3 already strips authorization, cookies, proxy authorization, host,
origin, and referer headers when a redirect changes its literal URI host,
scheme, or port. The public-address middleware independently checks each
untrusted destination. However, Tesla compares the raw host strings. A host
that differs only by case, a trailing dot, or IDNA representation can therefore
lose credentials even when both validated hops identify the same origin.

This applies beyond media fetches: Unfathomably's ATProto client sends bearer
authorization through the shared HTTP stack. The upstream Pixelfed implementation
compares only normalized hosts, so copying it directly would weaken protection
for scheme changes and non-default ports.

## Change

The BE now wraps Tesla's redirect handling with a canonical full-origin check:
HTTP scheme, IDNA-normalized host, and effective port. It restores caller
origin-bound credentials only for the same canonical origin and strips them for
host, scheme, or port changes. The redirect-stage filter drops a stale `Host`
header before the public-address middleware regenerates authority for the new
hop; the final credential policy preserves that regenerated authority while
preventing later middleware from reintroducing credentials cross-origin. The
existing public-address destination checks are unchanged.

Focused regressions were added for case/trailing-dot same-origin forwarding and
for stripping on host, port, and scheme changes.

## Qualification boundary

`mix format` was applied to the new middleware. The focused `mix test
test/pleroma/http_test.exs` was not run: the available Windows BE build previously
stopped in native `majic` compilation because `arpa/inet.h` is unavailable. The
source and tests are therefore implemented but not qualified; do not deploy this
change until the focused test passes on a suitable Linux build host.

No FE changes or production deployment were made.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_PIXELFED_REDIRECT_ORIGIN.md -->
