# Federation matrix current-head review: Diaspora and Castling.club

Review date: 2026-10-21

## Diaspora

Official repository: <https://github.com/diaspora/diaspora>

Default branch: `develop`. Official repository metadata and the default-branch
endpoint identify `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5` as the current head,
merged on 2026-07-28. It merges pull request 8481, whose head is
`d86451db663bef33329b63ce07172fe1b798fd6f`, titled "Migrate to Zeitwerk
autoloader". The PR contains eight commits and 208 changed files: 40 worker
files added, 40 removed, 17 renamed, and the remainder are references,
autoload configuration, federation namespace updates, and tests.

The full changed-file list was reviewed. Most of the diff is the mechanical
move from `Workers::*` to top-level `*Worker` classes, explicit Diaspora
exception/federation namespaces, and removal of manual requires. Rails railtie
selection and Zeitwerk conventions have no direct Elixir equivalent.
Federation dispatch and receive references follow the renamed classes; no
wire-format or delivery-policy change was found.

The maintenance jobs also replace full relation enumeration with `find_each`
for birthday notifications and expired export cleanup. Unfathomably already
uses bounded batches in its larger janitors, but attachment cleanup was loading
all local actor IDs into BE memory for an alias-reference filter. The BE now
expresses that membership as a PostgreSQL subquery and adds a regression case
proving a local ActivityPub Image alias still protects its media. This is an
adapted memory-bound improvement, not a port of Diaspora's Ruby worker
framework. The new regression case has not yet run on a supported Linux test
runner.

Disposition: current default-branch head fully reviewed; one bounded BE
improvement selected. No FE change or deployment follows from this patch.

## Castling.club

Official repository: <https://github.com/stephank/castling.club>

Current head reviewed: `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`, dated
2026-06-09. The seven-file patch adds npm's seven-day minimum release age,
updates the Nix/Node and JavaScript dependency versions, and adds the test-runner
types configuration. It does not change chess activities, move validation, or
ActivityPub delivery.

Security disposition: the transferable package-age protection is already
present in Unfathomably FE. Its `.yarnrc.yml` sets
`npmMinimalAgeGate: "1w"`, which gives Yarn the same seven-day quarantine
window. Yarn's [security guide](https://yarnpkg.com/features/security) and
[configuration reference](https://yarnpkg.com/configuration/yarnrc/#npmMinimalAgeGate)
document this setting. No duplicate config change was made.

## Scope boundary

These are two current-head records, not a completion claim for the matrix or a
review of either project's full history. Castling.club is patch-reviewed and
Diaspora is now patch-reviewed at its current `develop` head. The Diaspora
adaptation remains unqualified and undeployed.

<!-- end of review -->
