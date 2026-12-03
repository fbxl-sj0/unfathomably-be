# Upstream patch review - Batch AZ

Date: 2026-10-23
Scope: Pixelfed collection reorder commit `f617744851ff98899025117a97fb0f8ea712703c`.

## Source comparison

The upstream patch fixes collection item ordering after deletion on PostgreSQL. Native `FederatedTargetCuration` stores an explicit sparse `position` and orders by position, insertion timestamp, and permanent ID. Deleting an entry leaves remaining positions intact. The stable ID tie-breaker keeps equal-position rows deterministic across queries. Book-shelf ordering remains a separate contract; it is not treated as Pixelfed's dense album rank.

The relevant current BE files match the refreshed r4 capture:

| File | SHA256 |
| --- | --- |
| `lib/pleroma/federated_target_curation.ex` | `2092e5c859f700c6ec3ae3478a26d77eab9c1b2f6edbe96cdc9b5b8c37364af2` |
| `test/pleroma/federated_target_curation_test.exs` | `921775ea3e10b148e28d7541f9e03c828a22e59a404c6ca4a67fbf00c6fc9baf` |

## Qualification

`mix format --check-formatted lib/pleroma/federated_target_curation.ex test/pleroma/federated_target_curation_test.exs` passed. The focused invocation

`mix test --no-deps-check --max-cases 1 --seed 0 test/pleroma/federated_target_curation_test.exs`

passed 4/4 cases covering manual order, deletion with sparse positions, and stable equal-position/timestamp ties. The shared test selected for the refreshed capture remains unchanged at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`.

The run used PostgreSQL 16, one CPU, Erlang/OTP 29.0.3, and Elixir/Mix 1.20.1. The project pins OTP 29.1.1, so this is scoped owner qualification only. The exact focused log SHA256 is `932423a9a1af0f94cb5fe464b65d3306aff2c544172e3eda8d152521cb38ae3a`; the receipt is `E:\codex-state\unfathomably-be-neodb-scoped-20261023T134733Z-r4\r4-curation-qualification-receipt.json` with SHA256 `ea8195db9a9bfdf4ec11c2e51336892a2de7299416623cb5b72ad254481223e3`.

The matching ledger row is now scoped-qualified with release pending. No source, changelog, build artifact, or live node changed in this qualification step.