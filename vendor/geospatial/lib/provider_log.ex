# Project: Geospatial, Unfathomably fork
# File: provider_log.ex
# Purpose: Emit useful provider diagnostics without private lookup data.
# Responsibilities: Provider/operation identity and safe failure categories.
# Does not log URLs, credentials, addresses or arbitrary HTTP response bodies.

defmodule Geospatial.ProviderLog do
  require Logger

  def request(provider, operation) do
    Logger.debug("Geospatial #{inspect(provider)} #{operation} request")
  end

  def failure(provider, operation, reason) do
    Logger.error("Geospatial #{inspect(provider)} #{operation} failed: #{safe_reason(reason)}")
  end

  def skipped(provider, count) do
    Logger.warning("Geospatial #{inspect(provider)} ignored #{count} malformed features")
  end

  defp safe_reason({:http_error, status}) when is_integer(status), do: "HTTP #{status}"
  defp safe_reason({:exception, module}) when is_atom(module), do: inspect(module)
  defp safe_reason({:caught, kind}) when is_atom(kind), do: "provider #{kind}"
  defp safe_reason(reason) when is_atom(reason), do: Atom.to_string(reason)
  defp safe_reason(_reason), do: "provider returned an error"
end

# end of provider_log.ex
