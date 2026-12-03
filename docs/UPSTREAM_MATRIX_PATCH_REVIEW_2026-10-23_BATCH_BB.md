# Upstream patch review - Batch BB

Date: 2026-10-23
Scope: Pixelfed delivery-state commit `1975cba5fc3477918e196bea2acab0a937ec8a10`.

## Source comparison

The upstream fix makes a successful delivery clear failures even when the worker holds a stale process memo. Native delivery health is stored in the instance endpoint state. Success, failure, and slower reachability probes merge against current database state so an older snapshot does not erase a newer event. Cross-node serialization still requires HA-level qualification.

| File | SHA256 |
| --- | --- |
| `lib/pleroma/instances/instance.ex` | `45ac8e777c82a7800ea512be9d27c50688f2d78dd15fc03769ade1d1f56440da` |
| `test/pleroma/instances/instance_test.exs` | `358d92b7f0d3cdb3e904b2e48be8f16bf22c1756e928cf283ac4426c677ae23e` |

## Qualification

Formatting passed. Four targeted tests passed on PostgreSQL 16: successful recovery after a delivery failure; preservation across concurrent database connections; a successful probe preserving failures recorded during the request; and a failed probe not restoring health from before a successful delivery. The test command selected those exact locations; 23 other tests in the file were excluded.

The refreshed r4 source archive SHA256 is `e4781b21629d50887f8511d2bc600f657edbacac5efb3146568888191e30cb62`. The selected shared group-cursor test remains at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`. Focused log SHA256 is `3cc8939558a832cfc496c40f5b9df78ef486cb7362aa6f90e6591bd180a50bae`; receipt SHA256 is `c48f9459001d1cddf9f9fc204d5d6f98198bafe1fd53f06a0d89345827a42d29`.

The isolated runner used one CPU, OTP 29.0.3, and Elixir/Mix 1.20.1; the project pins OTP 29.1.1. This qualifies the current source behavior only. Cross-node HA qualification, global release checks, and rollout remain pending.