# Iceshrimp.NET CA-Certificate Build Review

Reviewed the current Iceshrimp.NET `dev` head `6ec06d40161368f358826e81621e5398a87aa09f`
and its preceding Docker commits `55c7c98aa77b820e83d63a0333c68bb6543d0627` and
`01cfddb044d4701fd9fc6d0e3201cbd368049096`. The commits add `ca-certificates`
to the SDK and runner build images and to the final runtime image, where the
Alpine base images did not yet carry the needed certificate update.

Unfathomably's runtime Docker stage already installs `ca-certificates` after
`apt-get update`. The build stage did not declare it explicitly, so the BE
Dockerfile now installs it before Hex/Rebar dependency retrieval. This is a
portable build-reliability improvement; it preserves the existing Ubuntu base
and TLS verification policy.

This change does not implement Iceshrimp.js's eMudhra SPKI denylist. Whether
the deployment's OS and bundled CA sources still trust those keys remains a
separate environment-level question and must be established before adding a
global TLS verification hook.

No image build or TLS verification test has been run for this candidate.
