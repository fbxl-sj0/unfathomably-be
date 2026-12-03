# Unfathomably BE
# File: mix/tasks/pleroma/configdb_encryption.ex
# Purpose: Re-encrypt existing ConfigDB rows after safe HA key installation.
# Responsibilities: Application startup and a finite maintenance result.
# Does not generate, print or persist encryption keys.

defmodule Mix.Tasks.Pleroma.ConfigdbEncryption do
  use Mix.Task
  @shortdoc "Rewrite ConfigDB values using the active external encryption key"
  def run(["rewrite"]) do
    Mix.Pleroma.start_pleroma()

    case Pleroma.ConfigDB.reencrypt_values() do
      {:ok, count} -> Mix.shell().info("Encrypted #{count} ConfigDB values.")
      {:error, reason} when is_atom(reason) -> Mix.raise("ConfigDB rewrite failed: #{reason}")
      {:error, _reason} -> Mix.raise("ConfigDB rewrite failed.")
    end
  end

  def run(_args), do: Mix.raise("Usage: mix pleroma.configdb_encryption rewrite")
end

# end of mix/tasks/pleroma/configdb_encryption.ex
