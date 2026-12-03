# Unfathomably source-layout qualification
# File: file_location_test.exs
# Purpose: Accept established protocol file spellings without hiding wrong namespaces.
# Does not skip source checks or change runtime module names.

Code.require_file("file_location.ex", __DIR__)

defmodule Credo.Check.Consistency.FileLocationTest do
  use ExUnit.Case, async: true

  alias Credo.Check.Consistency.FileLocation

  test "established ActivityPub document and PeerTube test filenames remain checked" do
    for {file, module} <- [
          {"lib/pleroma/http/activitypub_document.ex", "Pleroma.HTTP.ActivityPubDocument"},
          {"test/pleroma/http/activitypub_document_test.exs",
           "Pleroma.HTTP.ActivityPubDocumentTest"},
          {"test/pleroma/web/activity_pub/object_validators/peertube_video_update_test.exs",
           "Pleroma.Web.ActivityPub.ObjectValidators.PeerTubeVideoUpdateTest"}
        ] do
      ast = Code.string_to_quoted!("defmodule #{module} do end")
      assert :ok = FileLocation.verify(file, ast, [])
    end
  end

  test "protocol spellings do not authorize a different namespace" do
    ast = Code.string_to_quoted!("defmodule Pleroma.HTTP.ActivityPubDocument do end")

    assert {:error, Pleroma.HTTP.ActivityPubDocument, _expected} =
             FileLocation.verify("lib/foreign/http/activitypub_document.ex", ast, [])
  end

  test "the ActivityPub directory keeps its existing underscore spelling" do
    ast = Code.string_to_quoted!("defmodule Pleroma.Web.ActivityPub.NativeObject do end")
    assert :ok = FileLocation.verify("lib/pleroma/web/activity_pub/native_object.ex", ast, [])

    assert {:error, _module, _expected} =
             FileLocation.verify("lib/pleroma/web/activitypub/native_object.ex", ast, [])
  end
end

# end of file_location_test.exs
