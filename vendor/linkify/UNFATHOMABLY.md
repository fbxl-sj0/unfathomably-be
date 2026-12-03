# Linkify

Source is Pleroma Linkify v0.5.3 (23c6f6b809c8f1b9331a86431d0c24b2a51c9590).
This copy keeps the upstream parser and IANA list together. The local change
uses IDNA to match Unicode suffixes against that list. The parser uses the
encode/1 API available in IDNA 7 and 8.
The upstream README and licenses accompany the vendored source.
