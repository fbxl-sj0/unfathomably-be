# Cowboy source provenance

This is the complete Cowboy 2.21.0 Hex source package. The release includes
the HTTP/1 socket-backpressure correction previously carried as a local patch.

- Package archive SHA-256:
  `90b4d6fe91806054538349dbeabcac86315a3fdaec4eb491f5445259668398f6`
- Original [upstream fix](https://github.com/ninenines/cowboy/commit/3a630c07e1521abf63a1b9ea080509aa1337b60d).
- `UNFATHOMABLY-MANIFEST.json` records every package file and its hash.

Mix owns dependency resolution. Rebar3 compiles the vendored source with the
packaged configuration and Mix's Cowlib and Ranch, keeping the same dependencies
for clean and incremental builds.

<!-- end of UNFATHOMABLY.md -->
