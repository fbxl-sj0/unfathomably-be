# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.HTTP.WebPush do
  @moduledoc false

  def post(url, payload, headers, options \\ []) do
    list_headers = Map.to_list(headers)

    # A subscription endpoint is user-controlled. Keep the public-address
    # policy active here as a second boundary in case an old database row
    # predates endpoint validation or a public host later changes DNS answers.
    options = Keyword.put_new(options, :public_only, true)

    Pleroma.HTTP.post(url, payload, list_headers, options)
  end
end
