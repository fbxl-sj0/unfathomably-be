# Upstream matrix patch review: Hollo static media boundary

- Project: Hollo (`fedify-dev/hollo`)
- Reviewed head: `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081`
- Official source: https://github.com/fedify-dev/hollo/commit/e1523e6f9971b35dbff27017fb4d8a2bfc9b1081
- Relevant upstream change: replace the HTTP adapter and static-file middleware; reject hidden files and symlinks escaping the configured static root, add conditional requests, and clarify trusted-proxy header handling.

## Local finding

`Pleroma.Web.Plugs.UploadedMedia` checked media paths lexically for traversal,
then delegated the path to `Plug.Static`. The pinned Plug implementation uses
`:prim_file.read_file_info/1` for regular-file checks, which follows a symlink;
there was no check for symlink components between the upload root and the
requested media file. An existing or accidentally synchronized symlink could
therefore make a public media URL serve a file outside the configured upload
tree.

## Change

The media plug now checks each path component with `File.lstat/1` before
delegating to `Plug.Static` and returns the normal 404 response if a component
is a symlink or cannot be inspected. The configured upload root remains the
operator-selected trust boundary. A regression test creates a symlink to a
sibling file and expects 404.

This is a path-preflight defense, not an atomic open-by-handle guarantee against
a local process replacing a path between validation and `Plug.Static` opening
it. Incoming upload bodies remain bounded and parser-owned; Hollo's Node HTTP
server lifecycle and streaming adapter are not directly portable to this
Plug/Cowboy deployment, so they were not copied.

## Qualification status

The focused BE test is not qualified on this Windows toolchain: the prior Mix
attempt stops compiling the existing `:majic` dependency because Unix
`arpa/inet.h` is unavailable. The new regression test has not run on Linux yet.
No live deployment was made.
