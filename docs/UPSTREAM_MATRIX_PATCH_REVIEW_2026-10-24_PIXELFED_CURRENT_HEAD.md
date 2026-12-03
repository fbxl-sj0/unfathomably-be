# Pixelfed current-head patch review

Review date: 2026-10-24

Observed current head: `99462454d0ccecbf2e27dc8a07e56981b329daa6`.

This merge changes only `config/filesystems.php`, converting four local file
and directory permission settings with `octdec(env(...))`. That fixes the
usual case where a permission value is supplied by the environment as an
octal string, but appears to mishandle the unset-variable defaults:

- PHP parses literals such as `0644` as integers with decimal value 420.
- Laravel returns the `env()` default unchanged when the environment variable
  is absent.
- `octdec()` interprets its argument as an octal string. Therefore the
  integer default 420 is coerced to string `420` and interpreted as octal
  0420, not preserved as 0644. Defaults containing decimal digits 8 or 9
  are even more problematic because `octdec()` ignores invalid characters.

This is a likely Pixelfed default-configuration regression unless deployments
set every affected environment variable. A safe upstream fix would preserve
integer defaults or use octal-string defaults consistently, with coverage for
both absent and explicitly supplied environment values.

The BE search for this review found no configurable environment-driven file
or directory mode path. Its relevant filesystem modes are fixed octal
integer literals, so there is no direct code change to port. This finding
does not close the separate historical Pixelfed merge rows or the private
block-synchronization work.

No source files, changelogs, or runtime configuration were changed. No tests
or builds were run.

## Primary references

- [Pixelfed observed head](https://github.com/pixelfed/pixelfed/commit/99462454d0ccecbf2e27dc8a07e56981b329daa6)
- [PHP octdec manual](https://www.php.net/manual/en/function.octdec.php)
- [PHP integer literal syntax](https://www.php.net/manual/en/language.types.integer.php)
- [Laravel env helper](https://laravel.com/framework/docs/12.x/helpers#method-env)
