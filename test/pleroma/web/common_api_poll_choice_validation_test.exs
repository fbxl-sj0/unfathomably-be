# Project: Unfathomably BE
# File: common_api_poll_choice_validation_test.exs
# Purpose: Keep invalid poll option indices from becoming valid votes or exceptions.
# Responsibilities: Exercise public vote validation for malformed and negative indices.
# This file intentionally does not contain poll delivery or rendering tests.

defmodule Pleroma.Web.CommonApiPollChoiceValidationTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.CommonAPI

  import Pleroma.Factory

  test "rejects negative and malformed poll choice indices" do
    poll_author = insert(:user)
    voter = insert(:user)
    question = insert(:question, user: poll_author)

    assert {:error, _reason} = CommonAPI.vote(voter, question, [-1])
    assert {:error, _reason} = CommonAPI.vote(voter, question, ["not-an-index"])
  end
end

# end of common_api_poll_choice_validation_test.exs
