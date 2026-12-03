# AT Protocol Ozone review, 2026-10-21

## Reviewed upstream state

- Current `bluesky-social/atproto` `main` head: `de3db87b`, requiring patched Node.js versions for development and CI.
- Recent code changes inspected include `fc608769` (eMudhra intermediate-key checks), `400777b9` (moderation `needs-review` tags), and `bb7a1c7c` (shared rate limit and attribution logs for historical Ozone label replay).

## Unfathomably disposition

The eMudhra patch exposed a real transport gap and is addressed in `Pleroma.Emails.Mailer`: direct Mua SMTP TLS now uses the existing SPKI verifier. The other changes belong to Bluesky's Ozone moderation-service and AppView architecture. Unfathomably does not host an Ozone label service or expose `com.atproto.label.subscribeLabels`; adding an empty tags endpoint or an Ozone-only replay limiter would falsely claim service support. If an Ozone-compatible labeler is introduced later, historical replay must be bounded per process and cancellation-aware, with forwarding headers treated as attribution hints only.

The Node runtime update is not transferable to this Elixir application. This was a source review, not a test run, and no deployment was made.
