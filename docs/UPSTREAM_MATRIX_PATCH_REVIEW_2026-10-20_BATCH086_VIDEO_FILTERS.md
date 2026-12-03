# Upstream Matrix Patch Review: PeerTube video filters

## Source and transfer

PeerTube commit `172d446209c941e4c29b18df6173cc8ea704c45e` adds account video
preferences and structured category, language, and live/VOD filters. The local
video discovery path already exposes these metadata fields but previously
accepted only free text, limit, and offset.

The BE now accepts repeated category and language parameters plus a live-format
choice. It compares scalar and identifier-shaped JSON-LD values in the bounded
database query, before the query limit and result offset, while retaining the
existing public-visibility checks and query timeout. The FE adds these as
explicit local search filters, suggests values from received items, and keeps
the selected values in the current page state. No account schema or migration
was added.

## Qualification state

Regression cases cover case-insensitive category/language matching, map-shaped
category values, stable pagination after filtering, and live versus VOD
selection including unspecified live metadata. A FE parameter-builder test
covers repeated filters, duplicate removal, and omission of default values.
The tests, formatter, lint, build, deployment, and live behavior have not yet
been run; this change remains unqualified.

The PeerTube source commit is an application workflow rather than wire-level
ActivityPub behavior. This implementation transfers its user-visible filter
capability without copying PeerTube's account model or importing assumptions
about local video metadata.
