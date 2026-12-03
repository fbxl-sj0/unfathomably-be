# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

# Project: Unfathomably outbound email
# File: mailer.ex
# Purpose: Deliver queued email through the configured Swoosh adapter.
# Responsibilities: Apply adapter TLS trust and keep delivery enablement policy.
# Does not render templates, schedule jobs or manage SMTP infrastructure.

defmodule Pleroma.Emails.Mailer do
  @moduledoc """
  Defines the Pleroma mailer.

  The module contains functions to delivery email using Swoosh.Mailer.
  """

  alias Pleroma.HTTP.TLSKeyBlocklist
  alias Pleroma.Workers.MailerWorker
  alias Swoosh.DeliveryError

  @otp_app :pleroma
  @mailer_config [otp: :pleroma]

  @spec enabled?() :: boolean()
  def enabled?, do: Pleroma.Config.get([__MODULE__, :enabled])

  @doc "add email to queue"
  def deliver_async(email, config \\ []) do
    encoded_email =
      email
      |> :erlang.term_to_binary()
      |> Base.encode64()

    MailerWorker.enqueue("email", %{"encoded_email" => encoded_email, "config" => config})
  end

  @doc "callback to perform send email from queue"
  def perform(:deliver_async, email, config), do: deliver(email, config)

  @spec deliver(Swoosh.Email.t(), Keyword.t()) :: {:ok, term} | {:error, term}
  def deliver(email, config \\ [])

  def deliver(email, config) do
    email =
      Swoosh.Email.put_private(email, :hackney_options,
        ssl_options: Pleroma.HTTP.TLS.ssl_options()
      )

    case enabled?() do
      true ->
        email_config =
          config
          |> parse_config()
          |> protect_adapter_config()

        Swoosh.Mailer.deliver(email, email_config)

      false ->
        {:error, :deliveries_disabled}
    end
  end

  @doc false
  def protect_adapter_config(config) when is_list(config) do
    case Keyword.get(config, :adapter) do
      Swoosh.Adapters.Mua ->
        Keyword.update(
          config,
          :ssl,
          protect_mailer_ssl_options([]),
          &protect_mailer_ssl_options/1
        )

      Swoosh.Adapters.SMTP ->
        protect_smtp_config(config)

      _adapter ->
        config
    end
  end

  def protect_adapter_config(config), do: config

  defp protect_smtp_config(config) do
    cond do
      config[:ssl] in [true, "true"] ->
        # gen_smtp passes sockopts to the initial SSL connection.
        {transport_flags, options} =
          Enum.split_with(Keyword.get(config, :sockopts, []), &is_atom/1)

        Keyword.put(config, :sockopts, transport_flags ++ protect_mailer_ssl_options(options))

      config[:tls] in [:never, "never"] ->
        config

      true ->
        # STARTTLS upgrades an existing TCP socket. OTP needs the relay
        # identity explicitly because this call has no host argument.
        options = protect_mailer_ssl_options(Keyword.get(config, :tls_options, []))
        Keyword.put(config, :tls_options, put_smtp_relay_identity(options, config[:relay]))
    end
  end

  defp put_smtp_relay_identity(options, relay) when is_binary(relay) and relay != "" do
    relay = String.to_charlist(relay)

    if Keyword.has_key?(options, :server_name_indication) do
      options
    else
      case :inet.parse_address(relay) do
        {:ok, ip} ->
          # IP literals are certificate identities but are not DNS SNI names.
          options
          |> Keyword.put(:server_name_indication, :disable)
          |> Keyword.update!(:verify_fun, &require_smtp_ip(&1, ip))

        {:error, _} ->
          Keyword.put(options, :server_name_indication, relay)
      end
    end
  end

  defp put_smtp_relay_identity(options, _relay), do: options

  defp require_smtp_ip({verify, state}, ip) when is_function(verify, 3) do
    callback = fn cert, event, user_state ->
      with :ok <- verify_smtp_ip(cert, event, ip), do: verify.(cert, event, user_state)
    end

    {callback, state}
  end

  defp require_smtp_ip({verify, state}, ip) when is_function(verify, 4) do
    callback = fn cert, der, event, user_state ->
      with :ok <- verify_smtp_ip(cert, event, ip), do: verify.(cert, der, event, user_state)
    end

    {callback, state}
  end

  defp verify_smtp_ip(cert, :valid_peer, ip) do
    if :public_key.pkix_verify_hostname(cert, [{:ip, ip}]),
      do: :ok,
      else: {:fail, :hostname_check_failed}
  end

  defp verify_smtp_ip(_cert, _event, _ip), do: :ok

  defp protect_mailer_ssl_options(options) do
    options
    |> Pleroma.HTTP.TLS.ssl_options()
    |> TLSKeyBlocklist.protect_tls_options()
  end

  @spec deliver!(Swoosh.Email.t(), Keyword.t()) :: term | no_return
  def deliver!(email, config \\ [])

  def deliver!(email, config) do
    case deliver(email, config) do
      {:ok, result} -> result
      {:error, reason} -> raise DeliveryError, reason: reason
    end
  end

  @on_load :validate_dependency

  @doc false
  def validate_dependency do
    parse_config([])
    |> Keyword.get(:adapter)
    |> Swoosh.Mailer.validate_dependency()
  end

  defp parse_config(config) do
    Swoosh.Mailer.parse_config(@otp_app, __MODULE__, @mailer_config, config)
  end
end

# end of mailer.ex
