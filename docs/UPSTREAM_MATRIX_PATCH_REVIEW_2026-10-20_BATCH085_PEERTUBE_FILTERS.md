# Upstream Matrix Patch Review: PeerTube video preferences

## Commit

[PeerTube `172d446209c941e4c29b18df6173cc8ea704c45e`](https://github.com/Chocobozzz/PeerTube/commit/172d446209c941e4c29b18df6173cc8ea704c45e),
"initial commit for filters". The commit changes 46 files across user
preferences, import/export, search filtering, and video-list behavior.

The reviewed patch portions make category and language filters multi-valued,
preserve explicit empty selections when account defaults exist, allow category,
language, and live/VOD preferences to supply defaults, and avoid duplicate
search reloads when account settings arrive after the initial request. This is
an application workflow, not ActivityPub wire behavior, but it is a strong
pattern for the local video discovery experience.

## Local compatibility evidence

The received-video API already exposes category, language, broadcast/live
format, scheduled publication, and tags. The current FE hook sends only free
text, limit, and offset. It does not send structured category/language/live
filters or persist video preferences. Filtering the current response page in
the browser would be incomplete: a matching video can be on a later page, and
the existing pagination metadata would then misrepresent the search result.

## Disposition

Keep this as an open, worthwhile implementation candidate. A correct port needs
server-side structured filters applied before count and pagination, plus
account-scoped preference defaults that an explicit URL/search choice can
override. Preserve the distinction between an absent filter and an explicitly
empty selection. Do not infer categories or language from arbitrary text, and
do not filter only the current page.

This was a targeted review of the filter model, list reload behavior, and
available local video fields, not a line-by-line review of all 46 upstream
files. No BE/FE runtime source was changed and no tests, build, lint, or
deployment were run.

## Next implementation step

Review the local video discovery query and its tests as one bounded source pass.
Add category/language/live filters at the query layer, then thread validated
parameters through the FE hook and controls. Keep the user defaults in the
existing account settings mechanism, and test both URL overrides and pagination
before calling the feature complete.
