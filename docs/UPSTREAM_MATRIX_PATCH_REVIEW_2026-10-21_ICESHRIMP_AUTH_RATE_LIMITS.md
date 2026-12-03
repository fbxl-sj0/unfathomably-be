# Iceshrimp Authentication Rate Limits

Reviewed upstream commit `fdc3a3fa1c400206372aa3c8b4dddb2087d56f5c` from the
official Iceshrimp `dev` branch. The patch adds a limit of ten attempts per
hour, keyed by a hashed client IP, to password-reset completion, pending
signup completion, and email verification.

Unfathomably has different endpoint contracts, so the Iceshrimp handlers are
not copied. The behavior review found two relevant gaps and one existing
equivalent:

- Password-reset requests already have target-based and general request
  throttles. Password-reset token completion did not have its own client-IP
  bucket. It now uses the configured `password_reset` policy with a separate
  completion bucket.
- Email-confirmation resend already has client-IP and selected-target
  throttles. The one-time confirmation-link handler did not have its own
  client-IP bucket. It now uses the existing IP policy with a separate
  completion bucket.
- Account creation already passes through `app_account_creation`, which is
  keyed by the client IP for anonymous registration requests. No duplicate
  registration limiter was added.

Regression coverage checks that a first token action succeeds and a repeated
action from the same address is throttled. This records source disposition;
the tests have not yet been run in this batch.
