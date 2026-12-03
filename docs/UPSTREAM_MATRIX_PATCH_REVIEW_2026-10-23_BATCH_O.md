# Upstream matrix patch review: Batch O

This note resumes from the current canonical matrix tail and preserves the
existing Fedify Batch H work. It records a narrow set of exact-head findings;
it does not close the broader historical or Native API/UI queues.

## Exact-head findings

- Friendica addons `ce153ff6fe43bd21f08972acdd25e504bb6e2959` avoids returning
  a saved WebDAV password to the browser and treats a blank password field as
  “keep the saved value.” The same security and update-semantics gap existed in
  admin ConfigDB responses. Canonical BE now redacts password, token, and
  credential-shaped values and preserves an existing value when its field is
  submitted blank. Focused helper tests were added, but no tests or build have
  run, and the change is not deployed.
- Gancio's canonical repository is
  `https://framagit.org/les/gancio.git`, branch `main`, not the earlier guessed
  GitHub location. Current head is
  `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f`. The head is a release/changelog
  commit; its bundled location parser accepts numeric-coercible nullable
  coordinates and optional names. Local Ecto location handling appears
  compatible, but a focused parity test is still needed before closing that
  sub-finding. External-event UI ownership and canonical-link behavior have no
  established local gap. The earlier “unresolved remote” disposition is
  superseded by this exact Framagit identity.
- NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87` retains oriented image
  dimensions if preview generation fails. Canonical BE already implements and
  regression-tests this behavior in `priv/media_image.py` and
  `test/pleroma/helpers/media_image_driver_test.py`; no duplicate patch.
- WriteFreely `5d1bc057e86aafb6888bf301376b46ea5e0620e7` strengthens SSRF checks
  for embedded IPv4 in IPv6 and revalidates at dial time. Canonical BE already
  rejects the relevant translation/tunnel ranges, checks mapped addresses
  through IPv4 policy, pins the validated destination in Hackney, and
  revalidates redirects; no duplicate patch established.
- Iceshrimp JS exact-head source review remains blocked because its Forgejo
  commit endpoint returns the sign-in page. WAFRN's known Codeberg repository
  is resolved, but the exact commit endpoint returned 404 and its patch
  endpoint failed; those source dispositions remain open.

## Qualification and scope

- Current-head refresh receipt: `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv`
  (54 queried, 54 resolved, 0 unresolved). This is repository-head coverage,
  not patch-level audit completion.
- No existing matrix numerator or historical count is reduced by this note.
- The ConfigDB security implementation has not been tested, linted, built,
  synchronized to FE, or deployed. Its existing controller-response
  expectation also requires reconciliation with the new redaction behavior.
- A brief reported Proxmox 1/2 outage is noted as a possible gap in live-log
  coverage; no availability or service-health claim is made here.
