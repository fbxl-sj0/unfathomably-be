# Pleroma: A lightweight social networking server
# Copyright © 2017-2026 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.Web.ActivityPub.TranslationContextTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.Utils

  test "adds the FEP-22cd context only when translation metadata is present" do
    translated =
      Utils.make_json_ld_header(%{
        "translations" => [%{"type" => "Translation", "inLanguage" => "fr"}]
      })

    ordinary = Utils.make_json_ld_header(%{"content" => "hello"})

    assert "https://w3id.org/fep/22cd" in translated["@context"]
    refute "https://w3id.org/fep/22cd" in ordinary["@context"]
  end
end
