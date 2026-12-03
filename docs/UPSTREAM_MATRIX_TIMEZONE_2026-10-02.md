# Timezone backend and boundary-data qualification

The Mobilizon window includes `1bf5107a027066fddb4117c60fd5850c643ae2fb`,
which pins an older timezone dependency while its regression is investigated.
Unfathomably must assess its own pinned dependency instead of copying that
downgrade. The other changes in that patch retain separate assessment scope.

Our locked `tz_world` 2.5.0 recommends `TzWorld.Backend.SpatialIndex` and deprecates
DETS. Startup still explicitly selected DETS. A read-only production probe also
found no installed TZW1 data on social-a: `stored_version/0` returned `:enoent`.
Changing the backend alone would replace a deprecation with missing-data warnings
and would not make coordinate lookup operational.

The application now supervises SpatialIndex before background workers and HTTP
startup, so its synchronous load finishes before callers can query it.
Regression tests exercise the actual
supervision tree, default backend, longitude/latitude order, Geo points, concurrent
readers, invalid coordinates, uncovered points and preservation of the last good
index after a failed reload. Test shapes are generated locally; tests require no
network downloads, live accounts or production writes.

## Install and retain timezone boundaries

For source installs, run with the same user and production toolchain used to
compile the backend, from the source root:

```sh
MIX_ENV=prod mix tz_world.update --backends spatial_index --force
```

This downloads the trusted timezone-boundary-builder dataset over verified HTTPS
and writes `timezones-geodata.tzw1`. Do not set `TZWORLD_UNSAFE_HTTPS`, request the
obsolete DETS cache or enable ocean coverage unless it is actually needed.

The default directory belongs to the dependency's build. Operators keeping data
across dependency replacement or release upgrades should configure a persistent,
service-writable location outside `deps/` and `_build/`:

```elixir
config :tz_world, data_dir: "/var/lib/pleroma/timezones"
```

The example uses `--force` for a first install where the directory may not exist.
For routine updates to an existing directory, omit it to avoid re-downloading
already-current data.
Include it in the operator's data backup and node-synchronization policy. Build
one verified dataset and stage those same bytes on each HA application node;
timezone geometry is node-local lookup data, not database replication state.

If an empty dependency was compiled without its `priv` resource, its generated
build path may not exist even though the source package's `priv` directory does.
For a staged default-directory deployment, place the verified dataset in
`deps/tz_world/priv/`, rebuild the locked dependency with
`MIX_ENV=prod mix deps.compile tz_world --force`, and verify the configured build
path reads those same bytes before restarting. Do not guess or hand-create a
resource symlink, and do not change the lockfile to repair generated resources.
A separately configured persistent data directory avoids this build ownership.

After installation, restart the application or call `TzWorld.reload_timezone_data/0`
on its running node. An unrelated `mix run` process cannot reload the live node's
index. Verify `TzWorld.version/0` and known coordinates such as Toronto, Paris,
Sydney and Tokyo; keep both the data checksum and dataset version with deployment
evidence. Measure BEAM memory and lookup time on the actual locked version before
rollout. SpatialIndex holds packed geometry in memory; its off-heap binaries are
not fully represented by `:persistent_term.info/0`.

Do not download boundary data on every request or block ordinary application boot
on an external download. Missing-data warnings remain actionable, not suppressed.

## Qualification evidence

The corrected affected suite passed 214 tests, including seven new timezone tests.
The original backend passed five of seven and crashed on missing-directory reload.
An intermediate test expected a flattened error instead of the actual nested
backend error; correcting that assertion preserved the last-good-index test.
Scoped strict lint retained three inherited findings and introduced none.

Real land-only data version `2026d` passed Toronto, Paris, Sydney and Tokyo checks.
On the qualification host, startup took 7,531 ms, the measured BEAM memory increase
was 162,100,200 bytes, and 1,000 Toronto lookups took 9 ms. These are observations
on this host and dataset, not universal latency or memory guarantees.

Two Lemmy window patches and ten captured snac2 patches were also inspected in
this batch. Lemmy's table-specific index removals and OAuth error distinctions
retain local assessment scope. Four snac2 documentation-only patches and its
release-note reference do not introduce runtime changes; the deferred-request
timeline insertion was subsequently reverted. Its child-object lookup, resolved
signer/deferred-fetch policy and IPv6/HTTP transport knobs retain explicit local
assessment scope. In particular, comparing raw key URLs to actor URLs must not
replace Unfathomably's resolved, cryptographically bound signer identity.

This checkpoint does not complete the broader matrix review, dependency security
audit, full strict lint or final all-page browser/backend soak.

<!-- end of UPSTREAM_MATRIX_TIMEZONE_2026-10-02.md -->
