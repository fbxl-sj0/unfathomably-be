# Project: Unfathomably qualification tests
# File: qualification_safety_test.exs
# Purpose: Prove private-fixture guards reject production and redirected inputs.
# Responsibilities: Database, namespace, marker and owned-path negative controls.
# Does not open database connections or authorize container changes.

defmodule Pleroma.QualificationSafetyTest do
  use ExUnit.Case, async: false
  alias Pleroma.QualificationSafety, as: Safety

  @moduletag :ha_qualification

  setup do
    root = System.fetch_env!("UNFATHOMABLY_QUALIFICATION_ROOT")
    uploads = Path.join(root, "source/test/uploads")

    marker = %{
      "schema" => 1,
      "root" => root,
      "database" => "pleroma_test",
      "port" => 55_432,
      "namespace" => "net:[private]",
      "parent_namespace" => "net:[host]",
      "uploads" => uploads
    }

    repo = [hostname: "127.0.0.1", database: "pleroma_test", port: 55_432]
    {:ok, root: root, uploads: uploads, marker: marker, repo: repo}
  end

  test "matching private configuration is accepted", context do
    assert :ok == validate(context)
  end

  test "the host network namespace is refused", context do
    assert_raise ArgumentError, fn ->
      validate(%{context | marker: Map.put(context.marker, "parent_namespace", "net:[private]")})
    end
  end

  test "production PostgreSQL ports and remote hosts are refused", context do
    assert_raise ArgumentError, fn ->
      validate(%{context | repo: Keyword.put(context.repo, :port, 5432)})
    end

    assert_raise ArgumentError, fn ->
      validate(%{context | repo: Keyword.put(context.repo, :hostname, "192.168.250.41")})
    end
  end

  test "unowned database names are refused", context do
    assert_raise ArgumentError, fn ->
      validate(%{context | repo: Keyword.put(context.repo, :database, "pleroma")})
    end
  end

  test "uploads outside the owned root are refused", context do
    assert_raise ArgumentError, fn -> validate(%{context | uploads: "/tmp/unowned-uploads"}) end
  end

  test "legacy federated databases require explicit permission", context do
    repo = Keyword.put(context.repo, :database, "pleroma_test_federated1")
    assert_raise ArgumentError, fn -> validate(%{context | repo: repo}) end

    assert :ok ==
             Safety.validate!(
               context.marker,
               repo,
               "net:[private]",
               context.root,
               context.uploads,
               allow_federated: true
             )
  end

  defp validate(context) do
    Safety.validate!(context.marker, context.repo, "net:[private]", context.root, context.uploads)
  end
end

# end of qualification_safety_test.exs
