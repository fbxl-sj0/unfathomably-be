# Native instance configuration and capability freshness

## Peer lessons

Pixelfed's `e99893890b9f47dd69a9dd4948dbd03db389ad38` renders capabilities
from runtime configuration instead of adding an independently stale app cache.
Its full AppService patch was read in the earlier native comparison.

Pixelfed's `38effa1a18a6e45a2312287ff1b711e77f06b718` fixes directory banner
storage and cache values so they contain the intended JSON payload, not the
wrapped persistence row. Its complete runtime and regression patch was compared
here. Native ConfigDB stores typed terms; copying JSON-string encoding into this
path would change the native contract rather than repair it.

## Native changes

Instance query hooks now use the requested backend for the HTTP request, not
just the cache key. Existing MastodonClient cross-origin credential stripping
remains the authority for token isolation. Requests consume the query abort
signal so abandoned reads can be cancelled. A late cancelled response cannot
overwrite the persistent metadata snapshot even if transport cancellation loses
the race with body delivery.

The aggregate hook defaults to one minute of freshness. Normal query mount,
focus and reconnect behavior can then refresh metadata without adding a polling
timer to every component. An explicitly requested infinite policy remains valid.
Successful admin config saves invalidate only the accepting backend's v1/v2
metadata queries. A selection change while saving does not invalidate a different
server's metadata.

Cached v2 data no longer overrides a v1 response that withdraws v2 support.
The local snapshot reader rejects future or malformed timestamps and is memoized
per cache key, avoiding repeated JSON parsing on unrelated renders.

## Evidence and remaining boundaries

Eighteen focused FE cases exercise actual query hooks, real client Request
objects, cache invalidation and cancellation. Five isolated BE cases exercise
both HTTP instance endpoints, runtime feature flags and ConfigDB value/default
transfer. Qualification results are recorded separately; this text is not proof
that they passed.

Backend rendering already reads current application environment values directly.
Cross-node ConfigDB propagation, restart-required capabilities, complete MIME
enforcement/advertisement alignment, full suites/types/lint, deployment and every
page's ten-minute browser/backend soak remain required.

The existing admin config actions also swallow failed-save promises and lack the
report actions' session-owner guard. Those are retained source findings requiring
their caller/error and session-lifecycle workflows to be repaired, not silently
treated as successful saves or declared resolved by metadata invalidation.

<!-- end of UPSTREAM_MATRIX_NATIVE_CAPABILITY_FRESHNESS_2026-10-07.md -->
