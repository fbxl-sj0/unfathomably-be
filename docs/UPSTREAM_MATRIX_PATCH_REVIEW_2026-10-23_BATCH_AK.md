# Native API/UI NeoDB preview persistence comparison - 2026-10-23

## Foreign patch

Reviewed NeoDB commit [`71321cc81b60af577007c378b148e9cd03744b3f`](https://github.com/neodb-social/neodb/commit/71321cc81b60af577007c378b148e9cd03744b3f). Its Takahe preview-card path strips NUL from fetched HTML, bounds image dimensions to positive signed 32-bit values, and treats database encoding/data errors as permanent instead of retrying unchanged input. The exact patch is preserved at `E:\codex-state\native-api-ui-neodb-preview-invalid-char-20261023\71321cc81b60af577007c378b148e9cd03744b3f.diff`, SHA256 `2FF8D823F1BA79826A3DF387A7E1277F7D28C281C2A275735F95552A68BE16E7`.

## Native owner comparison

Unfathomably persists preview-card data in JSONB rather than the peer's fixed author/provider/image columns and integer dimensions. The native decoded-field boundary rejects NUL, invalid UTF-8, unsupported JSON and unsafe identifier URLs before persistence, preserves valid URL bytes, and normalizes optional dimensions. The foreign field-width and tracking-URL rewrites do not map to native storage and were not copied.

## Current-source evidence

All listed canonical BE files match the refreshed capture at `E:\codex-state\unfathomably-be-qa-refresh-20261023T080721Z-r5\source`:

- `lib/pleroma/web/rich_media/card.ex`: `14696400B408609C4AA03DBD6E9D09928267CEDA935C7703F434E778777C0E04`
- `lib/pleroma/web/rich_media/card_fields.ex`: `761AA97F128B50D71C89F3B099BEFD426896E0662C50683A386CF1E21DB5A588`
- `lib/pleroma/web/rich_media/parser/card.ex`: `408082F99E8AE8AF65713127700EA9D232289B7A336A3A3951A81F06C7C26877`
- `lib/pleroma/web/activity_pub/json_safety.ex`: `3CB2489244F7891FD54D7BB30B639C75F46F464F20B0768BE3843CE8C488D6FF`
- `lib/pleroma/web/rich_media/parsers/o_embed.ex`: `F55F2197012947E9B1C9FE33CA3CCC4AEC06A1421317948F0FA20C30227D33E0`
- `test/pleroma/web/rich_media/card_persistence_test.exs`: `E9E94592B094DBEA98EBA5C16A6154603E286F7F304DC570440170F9B4541263`
- `test/pleroma/web/rich_media/card_fields_test.exs`: `DB4C1CCAD999405417964D836F35B48C45434B874B0E5B4C0A5D77C9124A3532`
- `test/pleroma/web/activity_pub/decoded_nesting_boundary_test.exs`: `78E48C1D65CB00FFA524358434FD818FE80587D69D4C78D4DE76188DC4C85816`
- `test/pleroma/web/rich_media/parsers/o_embed_test.exs`: `BE23606BC1C6F87A65919D4E5E9179A41EF13B9382ABF28A95E479DB486557FB`

The existing `native-093-qualification.json` receipt (SHA256 `F1F736E0DECC8E88436393E872B159AD1D65C5ED1929896CB247A540FC6D4D27`) records 63/63 scoped tests, 50 regression cases, 70 strict checks, warning-as-error compilation and formatting. Its `card.ex` snapshot hash predates the current source; the current card-field and persistence test hashes match that receipt. No candidate-only rerun was made in this review.

The refreshed full BE run used the current captured tree and reported 12,604/12,623 passed, 19 failed, and 107 excluded. It ran OTP 29.0 while the project pins 29.1.1. Overall BE release qualification remains open; this comparison does not claim a fresh candidate-only pass or deployment readiness. Final changelog consolidation and social-b then social-a rollout remain pending. No product source, test, changelog, build artifact, or live node changed here.

## Disposition

Updated the exact ledger row to `native_preview_persistence_existing_native_owner_comparison_closed_release_pending`. The foreign behavior is covered by the existing native decoded-field and JSONB persistence boundary; global release qualification is tracked separately.