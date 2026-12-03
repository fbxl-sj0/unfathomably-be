# BookWyrm September 2026 matrix delta

BookWyrm's [work-view change](https://github.com/bookwyrm-social/bookwyrm/commit/56950560c9)
separates a literary work from a particular edition in its editing and display
flows. Unfathomably does not maintain BookWyrm's editable work/edition catalogue,
but its catalogue search previously labeled every federated result an edition.
The adapted change reports the cached ActivityPub `Work`, `Edition`, or `Book`
type to the frontend, and distinguishes validated Open Library work and edition
metadata without claiming metadata-only results are federated.

The [follow-request deletion change](https://github.com/bookwyrm-social/bookwyrm/commit/7c86c75bba)
and [signing-key reuse change](https://github.com/bookwyrm-social/bookwyrm/commit/347e613231)
were inspected but not copied. The former handles a BookWyrm-specific request
view; the latter optimizes a multi-recipient task, whereas Unfathomably signs
per-inbox worker jobs. Sharing parsed private keys across jobs would require a
separate key lifetime and invalidation design.

This is a selected patch review, not completion of BookWyrm's September history
or the full application matrix.

<!-- end of UPSTREAM_MATRIX_BOOKWYRM_2026-09-28.md -->
