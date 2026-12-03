<!--
Project: Unfathomably peer commit audit
File: UPSTREAM_MATRIX_NATIVE_TRANSPORT_EMBED_2026-10-05.md
Purpose: Record native transport follow-ups and retained actor/embed comparisons.
Responsibilities: Separate demonstrated defects, existing contracts and deployment.
This file does not claim full matrix qualification or production activation.
-->

# Native transport, actor schema and embed comparison

## Transport follow-ups

The preceding snac2 transport comparison led to a native pool-policy check.
The old pool omitted `public_only` from its route identity. Real worker/pool
checkout tests demonstrated that protected requests could reuse warmed trusted
IPv4 and IPv6 loopback connections without running connection-open validation.
Protected routes now remain separate. Unset, false and nil values retain their
historical trusted route, while protected requests still reuse protected routes.
This is a demonstrated pool-boundary defect, not proof of a public endpoint
exploit. Existing URL, DNS-answer and TLS validation remain in force.

Those tests also exposed an immediate worker-startup failure returning `:noproc`
instead of its cause. The worker now removes its pending route before sending
its failure and exiting; the creating caller flushes its completed monitor.
Stale checkout is retried and shutdown errors retain their original cause.
Regression cases cover private
destinations, repeated immediate failures, refusal and timeout without opening
real sockets or contacting federation peers.

## Mobilizon legacy actor column

Primary commit: `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4`.
Its complete official GitLab API diff removes the removal of `actors.todos_url`
from Mobilizon's todo-cleanup migration; it still drops the todo tables.
It does not introduce a new ActivityPub field or todo workflow.

The source-hash-matched native compiled actor schema is `Pleroma.User`, backed
by `users`, with 86 fields and no `todos_url`. Therefore this specific migration
repair has no native schema counterpart. Adding a dormant column would not
implement task federation and is not warranted by this patch. This disposition
does not claim that every optional Mobilizon actor property is supported.

## Gancio export settings

Primary commit: `14611e6bf4dd17a9e2c527b9cc9e4c62754a29cc`.
The complete official API diff adds `show_more` to generated widget attributes
and retains `sidebar` and `theme`. The subject's `share_more` spelling is not
the actual setting name. An anti-bot HTML patch response was not used as source.

Unfathomably's native oEmbed modal does not reconstruct a separate attribute
list. Its copy box and sandboxed preview consume the same server `html` value.
Tests preserve encoded provider options and replace preview, export and advisory
height together when the post changes. There is no equivalent missing-attribute
patch to transplant. Provider-specific widget controls are not invented here.

The native comparison did uncover a separate error transition: depending only
on `isError` missed a replacement request error while the modal stayed in an
error state. The effect now tracks the error and callback as well. The old owner
fails that new regression and the repaired owner passes it.

## Qualification and remaining scope

Evidence is retained under checkpoint `native-api-ui-082` in the audit state
tree, including pinned primary hashes, old-owner failure logs, native schema
proof, guarded formatter output and scoped lint reports. New tests are not
counted as inherited lint findings, and repeated qualification runs do not
increase the number of unique passing cases.

These changes are staged in the canonical BE and FE trees and both changelogs.
Consolidated release tests, remaining native comparisons, dependency/vendor
security checks, actual-wire matrix, HA rollout and browser/backend page soaks
remain required. No production test posts or other federation writes were made.
The existing private build, dependency and database trees were reused; only
small source overlays and evidence archives were transferred.

<!-- end of UPSTREAM_MATRIX_NATIVE_TRANSPORT_EMBED_2026-10-05.md -->
