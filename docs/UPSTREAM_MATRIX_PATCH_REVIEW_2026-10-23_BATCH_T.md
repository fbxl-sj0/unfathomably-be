# Upstream matrix patch review, batch T

Date: 2026-10-23

## Pixelfed filesystem-mode change

- Current head `99462454d0ccecbf2e27dc8a07e56981b329daa6` and preceding merge
  `5dd06228b93bdd9efb56987581c0ca616ae4346d` both contain the same change from
  `459794ad5e6f7f77458594288c2d921d05c68345`:
  <https://github.com/pixelfed/pixelfed/commit/99462454d0ccecbf2e27dc8a07e56981b329daa6>.
- The change applies `octdec()` to filesystem permission environment values so
  strings such as `0644` become numeric mode values. The defaults for public
  files, private files, and public directories remain PHP integer literals
  (`0644`, `0640`, `0755`), while the private-directory default alone is a
  string (`'0750'`). PHP interprets leading-zero integer literals as octal, then
  `octdec()` interprets its string argument as octal. With the environment
  unset, the three integer defaults are therefore converted a second time and
  produce unintended modes. The four defaults should consistently be octal
  strings if passed through `octdec()`.
- Primary language references: <https://www.php.net/manual/en/language.types.integer.php>
  and <https://www.php.net/manual/en/function.octdec.php>.
- This is a likely upstream filesystem-permission regression, not a local port
  candidate. The local BE has no matching `PF_FILESYSTEM_LOCAL_*` environment
  conversion; it uses Elixir octal integers for the protected staging files.
  No local uploader permission policy was changed on this basis.

## Disposition

- The repeated merge SHAs are one behavior change and are recorded once for
  patch-level disposition.
- No product source or changelog edit was justified. No tests, builds, lint,
  synchronization, deployment, or live filesystem checks were run.
- Continue with another not-yet-reviewed exact current matrix head. This
  upstream finding is not a local defect and does not alter coverage counts.
