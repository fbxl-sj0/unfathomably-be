# Gancio seven-day patch review

Repository: `les/gancio` on Framagit, branch `main`.
Reviewed window: commits recorded from 2026-10-12 through 2026-10-19.
Observed tip: `f5fab326ead2826a669f4a5b37a2f8ca5510a610`.
The repository API returned 45 commit records in the window, including merge
commits and the commits already represented by those merges. The review focused
on behavior-bearing patches and checked the final merged location parser rather
than treating an intermediate commit as the final contract.

## Changes applied locally

- Fixed event editing in the FE so resetting a selected physical venue sends
  `location_id: null`. The BE already distinguishes an omitted location field
  from an explicitly cleared one and has regression coverage for both atom- and
  string-keyed nulls. The prior FE request omitted the key when the location
  state was null, so the UI appeared to clear the venue but the saved event
  retained it.
- Added a focused FE action test for clearing a venue while editing.

## Interoperability findings

- Gancio's ActivityPub location parser accepts numeric-string coordinates and
  nullable coordinates. The BE already casts numeric strings into bounded
  floats and treats absent/null coordinates as optional.
- The location `name` contract changed more than once during the window. The
  parser briefly made it optional, but the later mainline commit
  `4cad467ec2ddb05eb681fd231e31417adcd24fe0` restored it as required. Do not
  describe optional names as Gancio's current behavior. Unfathomably retains
  its broader incoming Place tolerance; no global restriction was added because
  that would reject valid objects from other peers.
- Gancio's online-event work removes the synthetic place named `online`, keeps
  virtual locations distinct from physical venues, links the online destination
  from event cards, and includes timezone context. Unfathomably already parses
  `VirtualLocation` into `isOnline`/`onlineAddress`, exports online-only events
  in iCalendar, and exposes an online link in native event discovery. The
  standard event composer still has no explicit online-meeting URL field; a
  complete local-create implementation needs a deliberate outgoing
  ActivityStreams location representation, especially for hybrid events, and
  was not approximated with an undocumented field in this patch.
- Gancio now prevents editing, cancelling, or deleting imported external
  events and uses the origin URL as their canonical URL. This agrees with the
  existing rule that a remote ActivityPub object is controlled by its origin.
- Its RSS and iCalendar fixes account for events without physical venues,
  online locations, and missing end times. Unfathomably's event calendar
  already validates timestamps, emits a bounded `DTEND` only when later than
  `DTSTART`, and falls back to a safe online URL for an online-only venue. No
  arbitrary default duration was introduced.
- Private event metadata is a Gancio plugin/API facility for local sync keys.
  Unfathomably already has canonical ActivityPub object identities and no
  equivalent event-plugin API requiring that storage, so the migration and
  metadata endpoints were not copied.

## Other patch dispositions

- Gancio's public-event cache now includes relevant settings timestamps. Its
  query and cache are specific to Gancio's home-page federation toggle; no
  matching stale-cache defect was identified in Unfathomably's event discovery.
- Dynamic Application actor IDs address Gancio's mutable base URL and instance
  name settings. Unfathomably's local actor IDs are canonical and stable; no
  equivalent runtime identity rewrite was added.
- Plugin setting validation, custom plugin-path loading, plugin metadata APIs,
  SMTP test-setting isolation, Sequelize shutdown, TypeScript declarations,
  Zod default cleanup, Docker cache serialization, release-script guidance,
  and removal of the old config converter are specific to Gancio's runtime and
  administration model. They were reviewed and not ported into unrelated
  Unfathomably subsystems.
- Dependency, translation, release-version, changelog, test-only, and merge
  records did not contain an additional portable federation behavior change.

Primary upstream commits reviewed include:

- `1752f3ea29bd0ed88f3f21d828d064c2e05dd5cd` online-event workflow and
  validation feedback.
- `1e84c838572553e96adfb393c1cf3e7fd387f1d9` iCalendar end-time and online
  location export.
- `7fe099b985645e6b933b341d3a3eb38485bf139b` RSS rendering without a place.
- `14e7293626aa537758253fd5f990c74fb2a1c313` event/place association cleanup.
- `c16571d385950077a219ce724c8302a46d7314c7`,
  `f1ab546a407c047d8a6878a6550d04e46c35f720`, and
  `4cad467ec2ddb05eb681fd231e31417adcd24fe0` ActivityPub location parser
  evolution; final required-name state is from the last commit.
- `537baeb29da48d1d30129f8528be79c00177afb2` federated external-event
  handling.
- `ea03156de13a74bbb8cb77c5ffa9e343a98ecc20` private event metadata.
- `7fcc1713cb8ef96cc6fba714459a41817a4ee7ce` plugin settings validation.
- `79765258b1bd7989a701944a6c8df2b283e2c74f` live Application actor ID.
- `3ac882881a94b13d8e762b5c4905bb16e72fc55a` defensive RSS rendering.

