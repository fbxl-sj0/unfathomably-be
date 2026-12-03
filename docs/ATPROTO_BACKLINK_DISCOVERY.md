# ATProto reply backlink discovery

Unfathomably can use the public Constellation backlink index to discover a
small number of replies to public posts exported by locally linked ATProto
accounts. It does not subscribe to the Bluesky firehose.

The backend queries only locally exported public post AT-URIs. The query sends
those public identifiers to `https://constellation.microcosm.blue`; operators
can disable this lookup by setting:

```elixir
config :pleroma, Pleroma.ATProto, backlink_index_url: nil
```

The index is an optional discovery hint, not a source of truth. The worker runs
at most once per post every six hours across nodes sharing the Oban database,
reads one page of at most 100 references, and hydrates at most ten candidate
replies. Each candidate is fetched again through the normal ATProto AppView
bridge. Before ingestion, the fetched record must identify the requested reply
URI and its direct `reply.parent.uri` must exactly match the local post URI.
Invalid, missing, or incomplete index responses never trigger deletion or
unlike operations. A failed index lookup is recorded and retried on the next
cooldown interval.

The public index is best-effort and its API may change. Operators who require
all reply discovery to use only the configured AppView should disable it.
