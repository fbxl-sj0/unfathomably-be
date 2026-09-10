# Unfathomably geospatial patches

This directory vendors `geospatial` 0.3.4 from Codeberg revision
`dd38b8a60dfa72d9a8e104a4706bbd968c3033ba`, the current upstream revision as
of 2026-08-25.

The local patch keeps that release warning-clean on the supported Elixir 1.20
toolchain:

- pass the documented list argument to `Mix.Tasks.TzWorld.Update.run/1`;
- place `require Logger` inside the provider macro that emits Logger calls;
- remove an unreachable Pelias nil clause after the public helper has already
  handled nil values.

No provider behavior or public API is changed.
