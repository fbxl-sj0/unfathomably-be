# Project: Unfathomably BE
# File: user_email_plain_text_test.exs
#
# Purpose: Protect transactional plaintext email rendering from lost action
# links and HTML-encoded text.
#
# Responsibilities: Verify invitation and password-reset links remain usable
# in text mail and HTML entities are rendered as readable characters.
#
# This file intentionally does not contain email delivery behavior or
# production template rendering logic.

defmodule Pleroma.Emails.UserEmailPlainTextTest do
  use Pleroma.DataCase

  import Pleroma.Factory

  alias Pleroma.Emails.UserEmail
  alias Pleroma.UserInviteToken
  alias Pleroma.Web.Endpoint
  alias Pleroma.Web.Router.Helpers

  test "transactional text emails decode entities and retain action links" do
    inviter =
      insert(:user,
        name: "Reader &amp; &quot;Friends&quot; &#39;Circle&#39;"
      )

    invite = %UserInviteToken{token: "plain-text-email-test"}

    invitation_email =
      UserEmail.user_invitation_email(inviter, invite, "reader@example.test")

    invitation_url = Helpers.redirect_url(Endpoint, :registration_page, invite.token)

    assert invitation_email.text_body =~ "Reader & \"Friends\" 'Circle' invites"
    assert invitation_email.text_body =~ invitation_url
    refute invitation_email.text_body =~ "&quot;"
    refute invitation_email.text_body =~ "&#39;"

    reset_email = UserEmail.password_reset_email(inviter, "plain-text-reset-test")

    reset_url =
      Helpers.reset_password_url(Endpoint, :reset, "plain-text-reset-test")

    assert reset_email.text_body =~ reset_url
  end
end

# End of test/pleroma/emails/user_email_plain_text_test.exs
