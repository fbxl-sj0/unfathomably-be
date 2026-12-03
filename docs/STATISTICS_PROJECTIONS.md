# Native statistics refresh

Compatibility statistics count native accounts, including hidden authors and
ordinary service bots, while excluding protocol mirrors and internal accounts.
Activity ownership comes from the canonical `activities.actor` column used by
the application, not a possibly stale JSON copy.

The projection walks each actor's Create activities using the existing
actor/type/ID index, with its explicit null ordering. Locality is checked after
the indexed page window so it cannot turn each cursor into a broad bitmap scan
and sort. Nonlocal rows advance the cursor without contributing counts or
recent-activity timestamps. Each run fixes an upper ID per actor and uses ID keysets,
including when many rows share a timestamp. Pages start at 64 activities;
this is a checkout bound, not a cap on the reported totals. Object reply data is
looked up only for that page. No transaction spans multiple pages. PostgreSQL's
four-second statement deadline precedes the client deadline and is transaction
local. A confirmed statement timeout halves the page size and retries the same
cursor and upper fence, down to one activity; explicit administrative
cancellation is not retried. Accepted prefixes are neither lost nor counted
twice. A ten-minute refresh budget rejects incomplete scans rather than caching
partial totals. Calendar activity windows come from PostgreSQL UTC timestamps.

HTTP reads return the last complete cached projection while a coalesced task
refreshes it. Cold reads use the existing initial fallback until the first full
projection completes. A failure preserves the previous counts, logs the cause,
and applies the existing one-minute retry cooldown. A crashed refresh owner does
not prevent future attempts. No post, notification or protocol event is created.

Pages use short independent snapshots. Posts arriving after an actor's upper
fence are included on the next refresh; deletion concurrent with scanning can
also be reflected on the next hourly refresh. This is a cached operational
projection, not a transactional ledger. No schema change or new index is needed.

The twelve weekly activity buckets are accumulated in that same bounded scan,
including native registrations and explicit empty weeks. Both endpoints share
the hourly completed snapshot and background owner; neither runs a separate
weekly SQL aggregate. Cold weekly reads return an empty list until completion,
and expired reads retain the last complete list. Login counts remain zero
because login history is not retained.
