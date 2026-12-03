# Hubzilla addons current-head review

Source: [Hubzilla addons commit d8d774098c61af126df4d29564555033b6749a23](https://framagit.org/hubzilla/addons/-/commit/d8d774098c61af126df4d29564555033b6749a23)

The official Framagit API reports this as the `master` head, committed on
2026-09-08. The patch in `pubcrawl/pubcrawl.php` skips `to` members that are
not strings after a Forte-related bug supplied an array where a recipient was
expected.

The local `Pleroma.Web.ActivityPub.get_recipients/1` path already recursively
flattens recipient arrays, accepts string IRIs and supported `id`/`href` link
maps, and drops other shapes. No runtime port is needed. Added a focused
regression test for the nested-array and malformed-member case so this
interoperability behavior remains explicit.

The test has not been run: the known Windows BE test startup blocker is the
native `majic` dependency requiring POSIX `arpa/inet.h`. No deployment is
claimed.
