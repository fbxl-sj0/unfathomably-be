# snac2 and Streams Current-Head Review (2026-10-21)

## Refreshed upstream refs

- snac2 `master`: `b987757ecfdba0346a4f3b80c6f19175ead8d916`, 2026-10-21.
- Streams `dev`: `d7cf0472b7fef9052600d6f20ed8822c2dc51735`, 2026-08-23.
- Streams `release`: `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`, 2026-08-14.

Streams' `dev` ref is newer than `release`; both were checked rather than treating the release merge as the project's only current head.

## Patch dispositions

### snac2

- `7d3f1508cf50ea207f4a51ccbf667987d755d670` added a string-type guard before accepting a PeerTube `video/mp4` attachment href. Its immediate successor, `b987757ecfdba0346a4f3b80c6f19175ead8d916`, removed that entire `video/mp4` branch because the author found the fix worse. Do not port the reverted behavior as current upstream guidance; retain PeerTube attachment behavior as a separate compatibility test target.
- `7c36898eb20484149627fd31bd8b05aebad342d9` accepts either `RE: URL` or `RE:URL` while extracting a quote of the local author's own post. This is a plausible input-tolerance improvement, but a local change needs a source-level counterpart and regression cases proving it does not misclassify ordinary prose or unrelated links. No code change is made from the regex alone.

### Streams

- `cde71321d9d7e8c37a333286a5aefa5300773d21` changes inbound ActivityPub sanitization/storage so scalar JSON values are preserved rather than HTML-escaped before storage. This can avoid corrupting protocol data, but it is safe only when HTML escaping remains at rendering sinks. No equivalent local path was established, so this security-sensitive change is not copied.
- `ea4959137e17921cdaac5840efe31a02bb4bf7dc` normalizes Friendica BBCode list/table whitespace and tolerates unclosed list-item tags. The broad repeated string-replacement normalization and unmatched closing-tag removal need bounded input and parser regression coverage before adaptation; no direct local defect was established.
- `2ad155be6b7f142df740d5665cbba25cdde9c798` changes ActivityPub BBCode/source-content handling and cached HTML generation, including logging complete input/output content at `LOGGER_DATA`. The cache and format changes need local-path review; copying the content logging would risk exposing private message text and is explicitly not proposed.
- `9f29a244418277eece8c87f813babb1648c39728` adds early empty returns during stream loading/updating when access lists or channels are invalid, instead of redirecting. This addresses an AJAX/redirect-loop edge, but no local endpoint counterpart was established in this pass.
- `d7cf0472b7fef9052600d6f20ed8822c2dc51735` accepts array-valued activity verbs and selects the first object when an object array is received. The latter needs empty-array and multi-object semantics checks; copying the first-element behavior without a local schema/path proof could silently discard data.

## Result and next action

No runtime source change is justified by these patches without reopening the already-audited local BE call sites. The review yields three concrete follow-up targets for a fresh source pass: quote-prefix tolerance, Friendica BBCode list parsing, and Streams' loading/update redirect-loop behavior. The sanitizer/storage and object-array cases remain security- and semantics-sensitive. This review does not close either matrix lane or reduce historical commit-audit counts until the exact refs are joined to the canonical receipts.
