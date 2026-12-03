# Upstream Matrix Patch Review 2026-10-23 Batch AC

## Scope

Revalidated Discourse commit `1470aec65a9c9d11489e8c2fead981fc9965b441`,
"DEV: Security harden image processing by denying child processes". The exact
upstream patch is available at
https://github.com/discourse/discourse/commit/1470aec65a9c9d11489e8c2fead981fc9965b441.
This is Native API/UI candidate `native-api-ui-144`.

## Disposition

The local BE already denies decoder child creation on Linux. Image and media
commands go through `Pleroma.Helpers.MediaCommand.run_readonly/3` or
`run_readonly_to_device/4`, which invoke `priv/media_sandbox.py`. The sandbox
uses bubblewrap namespaces and seccomp. It denies child creation, network
access, ungranted file access, and writes. The Mogrify upload filter reaches
this boundary through `Pleroma.Helpers.MediaTransform`; trusted installed
drivers can launch separately filtered codecs, while uploaded lookalike scripts
receive no exception. This preserves codec execution without giving arbitrary
decoder code permission to spawn processes.

`test/pleroma/helpers/media_readonly_sandbox_test.exs` passed 30 tests on the
isolated Midcom Linux runner using Elixir 1.20.1 and OTP 29.0. Coverage includes
subprocess, fork and clone denial; network and file restrictions; resource and
time bounds; lookalike-driver rejection; and separately confined trusted
codecs. The captured source hashes match the canonical files:

- `lib/pleroma/helpers/media_command.ex`: `750D301743DECFDCF2020AF3F3E897053C09362B8BAB3C5F7DA3B3E7C8DC1C99`
- `priv/media_sandbox.py`: `9B9160D795FB02814CC130A580336F587B42719C53BE80FEDA0CE3628F951309`
- `test/pleroma/helpers/media_readonly_sandbox_test.exs`: `A18A8F8BD4FBA444DA09AC70B4584A2606FD5DFA6894E9CFA4EAB40DB1175CA7`
- `lib/pleroma/helpers/media_transform.ex`: `05B0B5752BB978EA867DC260D3BFAC968156806DAEBA2C18BE97EA5D78A32021`

Focused test log SHA256:
`C71A09CF469A305C0250865E99A91610FD1ACE6CBC95FB8DDADB3C8BD16D9021`.
The BE `changelog.txt` already records decoder child denial, so no duplicate
entry was added.

The CSV row is now `native_media_child_process_denial_implemented_linux_sandbox_qualified_closed`.
The Native API/UI tally moves from 1,368 dispositioned / 44 open-revalidation
to 1,369 / 43 / 1,412 total. The exact previous CSV is retained in the task
state directory for rollback comparison.

## Release qualification boundary

The full BE suite remains unqualified. Attempt 4 reported 12,604/12,623 passed,
19 failed, with zero bubblewrap errors. None of the listed failures is in the
media sandbox module. Its log SHA256 is
`BFAED9AD639D1F5938EBACB246C986B63A0EF397C55542F77C1C52C310A7D8C6`. The runner
uses OTP 29.0 while `.tool-versions` pins OTP 29.1.1. This candidate's focused
Linux behavior is qualified; the full BE release gate remains open.

No product code, FE source, live node, or deployment changed in this review.