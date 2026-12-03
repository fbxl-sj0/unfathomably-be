# Fedify WebFinger Patch Review, 2026-10-19

## Reviewed changes

- [Reject literal-null WebFinger responses](https://github.com/fedify-dev/fedify/commit/01f17a77404a17200624c544ea2661585b40c1ff)
- [Reject JSON-array WebFinger responses](https://github.com/fedify-dev/fedify/commit/110e47e406593099013609dc88aeb0d26fe2347a)
- [Correct the diagnostics overload design](https://github.com/fedify-dev/fedify/commit/2a60fb464475758a595d7d38e7d8c4e90959bb15)

## Disposition

The malformed-response hardening is already present in Unfathomably BE. Its
WebFinger decoder only accepts a decoded JSON map; JSON `null`, arrays, numbers,
and strings do not satisfy that match and are handled as invalid remote
responses. The Fedify TypeScript overload correction is not directly portable
to this Elixir codebase and does not identify a corresponding runtime defect.

Added regression coverage for the four non-object JSON response shapes. No
runtime behavior changed, so this test-only addition does not require a product
changelog entry.

## Qualification status

The focused test was not run in this Windows checkout. The preceding focused
Mix test attempt could not compile the `:gun` dependency because its build
invokes `uname`, which is unavailable in this PowerShell environment. Run the
WebFinger test on the supported Linux build runner before treating the new test
as qualified.

## PR #1296 commit-by-commit disposition

The PR was merged on 2026-10-16 and contains 11 commits. The full sequence was
reviewed, not just its final patch:

- `aa8ac015d411f8609192fb9243bbf23f287aaa99`: adds opt-in lookup result
  diagnostics. Useful for Fedify CLI tooling, but no matching end-user or
  operator caller in this BE was established.
- `f86bd10a5a38a1bbfff70e742797f5e028488e27`: initially excluded diagnostics
  from the context API; superseded by the later overload/runtime correction.
- `cbc8425f1add8908754e19f3e6bcbcb62881dffa`: distinguishes Fedify CLI lookup
  failures; no equivalent CLI workflow was identified here.
- `2a60fb464475758a595d7d38e7d8c4e90959bb15`: corrects TypeScript overload
  and option-forwarding behavior; not portable to Elixir.
- `01f17a77404a17200624c544ea2661585b40c1ff`: rejects literal-null JSON;
  covered by the BE's map-only decoder and the new regression test.
- `adbcaa2e75153acc57b0f8e9d8709cf2991de70d`: resynchronizes generated
  changelog content after a rebase; repository-maintenance-only.
- `110e47e406593099013609dc88aeb0d26fe2347a`: rejects array JSON; covered by
  the BE's map-only decoder and the new regression test.
- `e629393b200b733de055414783ed8c6cf5637e08`: clarifies the documented
  unexpected-server-error outcome; docs-only.
- `620c09284b4861f411fdd6b7b706cb45fae913c7`: adds a gateway-specific CLI
  regression test; no matching portable-actor CLI path was found in this BE.
- `930017833275221ad67c4f1c1cbce998247a19b4`: adds contributor attribution
  to changelog entries; project-process-only.
- `564e945f844690b57708628170116383f67de450`: clarifies that unrecognized
  failures can still reject the diagnostic promise; docs-only.

No further runtime behavior change was selected from this PR. The full
repository's post-merge current head was not independently established because
GitHub's commit-history endpoint was inaccessible from this browsing session.
