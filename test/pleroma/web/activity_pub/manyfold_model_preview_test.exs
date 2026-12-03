# Unfathomably Manyfold model preview tests
# -----------------------------------------
#
# File: manyfold_model_preview_test.exs
#
# Purpose:
#   Prove that public Manyfold HTML is reduced to a safe model-file reference.
#
# This file intentionally does not contact a remote Manyfold instance.

defmodule Pleroma.Web.ActivityPub.ManyfoldModelPreviewTest do
  use Pleroma.DataCase, async: true

  alias Pleroma.Web.ActivityPub.ManyfoldModelPreview

  test "extracts a same-origin STL file from a Manyfold model card" do
    html = """
    <div class="preview-card">
      <a href="/models/abc123/model_files/def456">Open</a>
      <code>replacement-part.stl</code>
      <span>+</span>
      <code>OBJ</code>
    </div>
    """

    assert {:ok, preview} =
             ManyfoldModelPreview.parse_html(html, "https://models.example/models/abc123")

    assert preview == %{
             file_name: "replacement-part.stl",
             format: "stl",
             url: "https://models.example/models/abc123/model_files/def456.stl"
           }
  end

  test "extracts a same-origin PLY file from a Manyfold model card" do
    html = """
    <div class="preview-card">
      <a href="/models/abc123/model_files/ghi789">Open</a>
      <code>scan.ply</code>
    </div>
    """

    assert {:ok, preview} =
             ManyfoldModelPreview.parse_html(html, "https://models.example/models/abc123")

    assert preview == %{
             file_name: "scan.ply",
             format: "ply",
             url: "https://models.example/models/abc123/model_files/ghi789.ply"
           }
  end

  test "rejects cross-model and unsupported file links" do
    html = """
    <div class="preview-card">
      <a href="https://models.example/models/other/model_files/def456">Open</a>
      <code>replacement-part.3mf</code>
    </div>
    """

    assert {:error, :not_found} =
             ManyfoldModelPreview.parse_html(html, "https://models.example/models/abc123")
  end

  test "rejects credentials embedded in a model file link" do
    html = """
    <div class="preview-card">
      <a href="https://viewer:secret@models.example/models/abc123/model_files/def456">Open</a>
      <code>replacement-part.stl</code>
    </div>
    """

    assert {:error, :not_found} =
             ManyfoldModelPreview.parse_html(html, "https://models.example/models/abc123")
  end
end

# end of manyfold_model_preview_test.exs
