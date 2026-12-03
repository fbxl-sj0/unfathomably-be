# OAuth client diagnostics

Bluesky OAuth failures produce one finite stage/reason warning at the failed
operation. Stages distinguish protected-resource metadata, authorization-server
metadata, pushed authorization, callback state, code exchange and token refresh.
HTTP failures include only their numeric status; transport, content, token and
identity failures use fixed codes. Request URLs, codes, state, PKCE material,
DPoP keys/nonces, tokens, user profiles and response bodies are never diagnostic
values. Unknown HTTP errors are not forwarded into job errors or API callers.

The settings page still receives the existing generic failure redirect. These
warnings help operators locate the failed boundary without exposing account
existence or provider credentials to a browser. Existing third-party-login
callback diagnostics remain in place; this does not add duplicate login logs.

Successful token responses must contain bounded, nonempty access and refresh
tokens, the DPoP token type and the requested scope. Initial exchanges must match
the DID bound to callback state. Refresh responses may omit `sub`; a supplied
subject must be well formed and is checked against the linked DID by the caller.
Token strings match the encrypted-store 16-KiB limit, and scopes match the
request store's 4-KiB limit. Malformed fields are rejected rather than coerced.

Callback state is claimed by one atomic database deletion before network work.
Concurrent replays cannot both exchange the code or raise stale-delete errors.
Wrong issuers and expired requests do not consume valid state. Positive PAR
expiries are honored up to the ten-minute local maximum, including durations
shorter than a minute. Explicit invalid expiries are rejected; an omitted expiry
retains the existing bounded fallback for compatible providers.

No new OAuth provider, identity permission, firehose or browser token storage is
enabled by these diagnostics. Keep ordinary HA and security qualification gates.

<!-- end of oauth-diagnostics.md -->
