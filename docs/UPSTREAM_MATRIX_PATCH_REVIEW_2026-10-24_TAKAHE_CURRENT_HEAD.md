# Takahē current-head review - 2026-10-24

Source: [jointakahe/takahe](https://github.com/jointakahe/takahe). The official GitHub commit API reports current head `d45f22c9c2f5e4feec9f9692c36b8385d51ec981`, dated 2024-08-28. No later commits were present in the current branch history.

## Findings

- The current head only adjusts development dependencies for Windows and ignores a virtual environment directory; no application behavior changed.
- `72eb6a6271d722a8e06bf2f916c62f72f333c3be` adds `application/activity+json` to signed GET `Accept`. Unfathomably's shared ActivityStreams Accept value already includes that media type, the ActivityStreams JSON-LD profile, and `application/json`.
- `f86f3a49e4185b37db0cffa3be9458f6279537ec` handles a remote report with absent `content`. Local `Pleroma.Web.AdminAPI.ReportView` explicitly checks for nil and returns a nil API content value, so that Django model failure does not transfer to this read path.
- `8f17b8191277fd4330a897a0166e7a87c97e62d2` fixes the Takahē admin announcement edit redirect. It is framework-specific and does not expose a corresponding local ActivityPub defect.
- No safe runtime port was identified from the inspected tail.

## Disposition

No source change is justified. The official head is dormant since 2024-08-28; the behavior fixes examined are already covered or framework-specific. This review is not included in the provisional 40/53 count because its exact row-to-SHA join against the selected CSV remains unreconciled.

No source, changelog, test, build, deployment, or CSV disposition was changed.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_TAKAHE_CURRENT_HEAD.md -->
## Frozen-corpus count reconciliation

The earlier `40/53` provisional count is superseded. The latest exact joined checkpoint is `47/53`. This supplemental current-head review remains outside the exact count until it is joined against the frozen CSV; the CSV was not changed in this pass.
