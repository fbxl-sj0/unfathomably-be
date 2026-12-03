# SourceHut microblog.pub current-head patch review

Reviewed 2026-10-23.

## Ref and patch

- Repository: `https://git.sr.ht/~tsileo/microblog.pub`
- Ref: `refs/heads/v2`
- Current ref observed during review: `9c8693ea555d6363c8e56798df640489fa6b4f44`
- Parent: `febd8c3d260ffafdb77d7584ce42b4092181ed94`
- Commit: [Quick hotfix for retries](https://github.com/tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44)

The patch changes retry-exhaustion checks in incoming and outgoing activity
processing from equality with the retry limit to greater-than-or-equal. This
keeps work terminal if a persisted or raced counter has already moved beyond
the configured boundary.

## Unfathomably comparison

The backend delegates ordinary worker retry counts to Oban. The shared
`Pleroma.Workers.WorkerHelper` passes the configured queue retry budget as
Oban's `max_attempts`; worker code does not implement the same equality-based
exhaustion test. The custom persistent hydration retry path also uses a strict
less-than budget check. A search of the backend retry code found no equivalent
`tries == max_retries` condition to repair.

## Disposition

Reviewed, no direct port. The upstream guard is sound for its own retry
counter, but the analogous Unfathomably paths already express bounded retries
without equality-sensitive exhaustion. No product source or changelog change
is justified by this commit. This closes only this ref's reviewed retry
hotfix, not the full microblog.pub history or the wider matrix audit.
