# Flohmarkt FEP-0837 Intent interoperability

## Evidence reviewed

- FEP-0837 requires globally unique Intent identifiers and recommends
  `#primary` and `#reciprocal` fragments for Intents belonging to a Proposal.
- Its currency example identifies the currency through `resourceConformsTo`
  and represents the numeric amount with `hasUnit: one`.
- Flohmarkt's 2026-03-14 project update says currencies now use global URL
  identifiers, usually Wikidata entities, while still allowing custom
  currencies. Its 2026-03-17 update reports replication using FEP-0837
  Proposal and Intent objects.

Sources:

- [FEP-0837: Federated Marketplace](https://fep.swf.pub/fep/0837/fep-0837.html)
- [Flohmarkt project updates](https://flohmarkt.fyi/?newsitems=40)

## Local change

`Pleroma.Web.ActivityPub.Marketplace` now assigns deterministic fragment IDs to
both Intents, uses `one` for the reciprocal amount's unit, preserves the
existing currency-code-to-Wikidata mapping, and accepts a supplied absolute
HTTP(S) currency URL. It does not guess a global identifier from an arbitrary
display label or fetch that URL. Regression coverage checks the IDs, quantity
unit, explicit URL handling, and the unknown-label fallback.

## Scope and qualification

This is a direct wire-format improvement based on the FEP and Flohmarkt's
published implementation updates. It is not a claim that every current-head
Flohmarkt commit was inspected or that the matrix CSV row is closed. The focused
test was added but not run in this Windows environment; backend qualification
is still required before closing the matrix row or deploying this change.

## Negotiation workflow follow-up

The reviewed change covers publishing Proposal/Intent objects; it does not
establish end-to-end negotiation support. FEP-0837 describes responses as an
`Offer` containing an `Agreement`, followed by the proposer sending `Accept` or
`Reject`. Keep the Flohmarkt marketplace lane open until both inbound and
outbound agreement handling, authorization, and user-facing response workflow
are demonstrated. Ordinary replies or DMs are not equivalent to this protocol.

FEP-0837 remains a draft, so this is an interoperability follow-up rather than
a claim of a stable, universally deployed contract. The existing currency URI
and deterministic Intent-ID changes remain unqualified and must not be
deployed solely on the basis of this review.
