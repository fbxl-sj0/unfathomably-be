# Unfathomably book metadata tests
# ---------------------------------
#
# File: isbn_test.exs
#
# Purpose:
#
#   Keep catalogue and shelf ISBN handling on the same checksum rules.
#
# This file intentionally does NOT test provider HTTP responses.

defmodule Pleroma.ISBNTest do
  use ExUnit.Case, async: true

  alias Pleroma.ISBN

  test "accepts formatted ISBN-10 and ISBN-13 identifiers" do
    assert ISBN.valid?("0-306-40615-2")
    assert ISBN.valid?("978-0-306-40615-7")
  end

  test "rejects bad lengths, check digits, and non-text values" do
    refute ISBN.valid?("978030640615")
    refute ISBN.valid?("9780306406158")
    refute ISBN.valid?("0-306-40615-3")
    refute ISBN.valid?(nil)
    refute ISBN.valid?(<<255>>)
  end
end

# end of isbn_test.exs
