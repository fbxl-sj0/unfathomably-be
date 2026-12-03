# Project: Unfathomably private qualification
# File: qualification_schema.ex
# Purpose: Bring the marked private database schema current before application startup.
# Responsibilities: Test-only namespace safety, temporary migration pool and teardown.
# Does not create/drop databases, weaken boot requirements or touch production repositories.

defmodule Pleroma.QualificationSchema do
  @moduledoc """
  Prepares schema changes in an existing, explicitly marked private QA database.
  """

  alias Ecto.Migrator
  alias Pleroma.QualificationSafety
  alias Pleroma.Repo

  def prepare! do
    if Process.whereis(Repo) do
      raise ArgumentError, "private schema preparation requires a stopped application repo"
    end

    repo = Application.fetch_env!(:pleroma, Repo)
    QualificationSafety.assert_private!(repo)
    {:ok, _} = Application.ensure_all_started(:ecto_sql)

    # Migrations need a normal pool, not Sandbox-owned transactions: concurrent
    # index DDL cannot run inside those transactions. Startup options override
    # only this temporary process; the application's Sandbox config is unchanged.
    # Ecto's migrator needs two connections for migration work and its lock.
    {:ok, pid} = Repo.start_link(pool: DBConnection.ConnectionPool, pool_size: 2)

    try do
      Migrator.run(Repo, :up, all: true, log: false)
    after
      Supervisor.stop(pid)
    end
  end
end

# end of qualification_schema.ex
