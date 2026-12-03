# microblog.pub retry ceiling review

Date: 2026-10-24

## Matrix identity

The frozen provider CSV records `~tsileo/microblog.pub` v2 at
`9c8693ea555d6363c8e56798df640489fa6b4f44`. SourceHut remains the canonical
development host, but its public ref endpoint was not readable in this pass.
The project's GitHub README says GitHub is only a mirror; the mirror's v2
history reports `9c8693e` as its latest commit, dated 2023-07-14. That short
SHA matches the frozen ref, which corroborates the recorded snapshot but does
not independently prove that SourceHut still points to it.

## Reviewed change

Commit `9c8693ea555d6363c8e56798df640489fa6b4f44` changes both incoming and
outgoing retry termination from equality with the retry maximum to a greater-
than-or-equal check. This prevents an activity whose retry counter has already
overshot the limit from being scheduled again indefinitely.

## Local counterpart and disposition

No runtime patch is warranted from this commit. The local ActivityPub workers
use Oban's bounded `max_attempts` lifecycle; the custom remote-fetch terminal
guard uses `job.attempt >= job.max_attempts`; and the Nostr profile-backfill
candidate query admits only rows whose recorded attempts are below its
configured ceiling. The local retry paths therefore already enforce the
relevant boundary without relying on equality.

No source or changelog files were changed, and no tests or deployment were
performed. Keep the microblog.pub canonical-head status unresolved until the
SourceHut ref can be read; do not rewrite the frozen CSV based on the mirror.
