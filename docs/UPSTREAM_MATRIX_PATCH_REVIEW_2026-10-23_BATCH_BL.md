# Upstream Matrix Patch Review: Batch BL

Date: 2026-10-23

## Dokieli

- Head: `a7b2c21f3a12e630c1a38a2c83387669418bbd47`
- Change: rename an edit-name input's HTML `name` from `name` to `user-name`
  because the document sanitizer removes or rewrites the former.
- Disposition: `different_ui_and_sanitizer`; the local account editor uses
  controlled React fields rather than constructing this sanitized profile form.
  No equivalent fix is warranted.
- Source: <https://github.com/dokieli/dokieli/commit/a7b2c21f3a12e630c1a38a2c83387669418bbd47>

## Friendica

- Head: `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`
- Change: when an incoming remote-follow URL is a PeerTube video/item rather
  than an actor, resolve the item before contact probing so the user can reach
  its local display page.
- Local comparison: the remote interaction route enters
  `NativeObjectResolver.resolve/2`; the resolver fetches through the contained
  remote-object pipeline and returns Create-backed statuses or recognized
  public native resources. It also applies visibility and resource checks.
- Disposition: `core_item_resolution_already_present`; do not duplicate the
  fetch path. The precise Friendica-style redirect destination is not claimed
  as runtime-qualified by this source comparison.
- Source: <https://github.com/friendica/friendica/commit/7f4568c91c65fc0ac0df75a75fc9e6696c9e3604>

## Batch result

- Exact-head patches reviewed: 2.
- New product-code changes: 0.
- Core behavior already present locally: 1.
- UI-specific/no-equivalent path: 1.
- Tests/builds/deployment: not run; no product code changed.
