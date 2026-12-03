# AT Protocol TLS mitigation review, 2026-10-21

## Upstream change

Bluesky `atproto` commit `fc608769` adds a Node preload that checks eight compromised eMudhra intermediate SPKI hashes across the presented certificate chain, including HTTPS clients outside its normal safe-fetch wrapper. The key set matches Unfathomably's existing `Pleroma.HTTP.TLSKeyBlocklist` exactly.

## Gap and repair

The existing BE verifier covered the Tesla/Gun/Hackney/Finch outbound HTTP adapters, but Swoosh's Mua mail adapter opens TLS directly through `:ssl.connect`. Added the same verifier to the Mua adapter's `ssl` options at the Pleroma mailer boundary. The protection forces peer verification, composes with an existing custom verifier, and preserves the configured CA source and hostname-check options. Other mail adapters are unchanged.

Focused regression coverage checks Mua option wrapping, trust-bundle preservation, custom verifier delegation, and no changes to SMTP adapter settings. Tests have not yet been run. FE and live servers have not been updated in this source-review step.
