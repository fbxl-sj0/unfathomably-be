# Gancio external-event review

Reviewed the current matrix head on 2026-10-22:

- Gancio `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f`, release changelog update.
- `ea03156de13a74bbb8cb77c5ffa9e343a98ecc20`, private event metadata for API
  clients and plugins.
- `537baeb29da48d1d30129f8528be79c00177afb2`, external federated-event
  handling, including canonical source URLs and restrictions on editing or
  cancelling externally managed events.

The private metadata API is not a fit for ActivityPub object data: Gancio
explicitly keeps those plugin values out of federation and the user interface.
Its external-event handling does transfer. Unfathomably already limits event
management to the local organizer, and its status serializer exposes the
ActivityPub object's canonical `url`. Event cards previously omitted that
source URL. The FE now shows a source link only for a valid external HTTP(S)
URL, rejects credentials and same-origin links, and opens the source separately.

The event remains locally viewable and joinable; the link supplements rather
than replaces those interactions. No event data or delivery behavior changed.

Qualification and deployment were not run in this review pass.
