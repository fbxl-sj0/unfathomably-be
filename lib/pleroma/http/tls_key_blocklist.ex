# Project: Unfathomably BE
# File: tls_key_blocklist.ex
#
# Purpose:
#   Reject TLS certificate chains containing eMudhra public keys revoked after
#   the 2026 key compromise.
#
# Responsibilities:
#   - Compose the key check with each adapter's existing certificate verifier.
#   - Retain hostname verification and configured CA trust sources.
#   - Fail closed if a presented certificate cannot be inspected.
#
# This file intentionally does NOT contain:
#   - HTTP request routing or proxy policy.
#   - A replacement CA bundle.
#   - Protocol-specific federation behavior.
defmodule Pleroma.HTTP.TLSKeyBlocklist do
  @moduledoc false

  require Record

  @otp_certificate Record.extract(:OTPCertificate,
                     from_lib: "public_key/include/OTP-PUB-KEY.hrl"
                   )
  @otp_tbs_certificate Record.extract(:OTPTBSCertificate,
                         from_lib: "public_key/include/OTP-PUB-KEY.hrl"
                       )

  Record.defrecordp(:otp_certificate, @otp_certificate)
  Record.defrecordp(:otp_tbs_certificate, @otp_tbs_certificate)

  @tls_option_keys [:tls_opts, :ssl_options, :proxy_ssl_options, :transport_opts]

  @compromised_spki_hashes MapSet.new([
                             "49dd353dc2b919a3770645117d0e60c16115e7d1bc259eefe734b00ea434fe5f",
                             "5c0660a2b164910d8ff589c18e14552e9e0ec237dcefe2cb736d41a4811f81a0",
                             "63ecefee431d49523bc1136c4e72d0206a477086caf606cd5cf025686c109cf8",
                             "92c063d67e8f14db71d288e11266ffdaf69cbf115f7bab14f3bc2f68d25e0e30",
                             "ebed6475c2c2d80fcb199f3fe8dd6e6b3ce60b77eb15d4e42c3dec0c6f5b5105",
                             "ec4ffa1ad0ac88081314b7aaffef6a91f97cd57291bb5ba686c5415f5eb4f6b6",
                             "43bffa19d6ef651451f6841e019931e96f6f2eaeff28ab4b6f1ce4576de2717b",
                             "e0254c7fcdc265e2f0f8a428dabb75ab4ae039b4872d62f5ee57f0877d5a8a41"
                           ])

  @doc false
  def protect_adapter_options(options, adapter) when is_list(options) do
    options =
      Enum.reduce(@tls_option_keys, options, fn key, acc ->
        case Keyword.fetch(acc, key) do
          {:ok, tls_options} -> Keyword.put(acc, key, protect_tls_options(tls_options))
          :error -> acc
        end
      end)

    case tls_option_key(adapter) do
      nil -> options
      key -> Keyword.put(options, key, protect_tls_options(Keyword.get(options, key, [])))
    end
  end

  @doc false
  def protect_tls_options(tls_options) when is_list(tls_options) do
    unless Keyword.keyword?(tls_options) do
      raise ArgumentError, "TLS adapter options must be a keyword list"
    end

    tls_options
    |> Keyword.put(:verify, :verify_peer)
    |> Keyword.update(:verify_fun, {&__MODULE__.verify_fun/3, :default}, &wrap_verify_fun/1)
  end

  def protect_tls_options(_invalid),
    do: raise(ArgumentError, "TLS adapter options must be a keyword list")

  @doc false
  def wrap_verify_fun({verify_fun, user_state} = existing) when is_function(verify_fun, 3) do
    if verify_fun == (&__MODULE__.verify_fun/3) do
      existing
    else
      {&__MODULE__.verify_fun/3, {:delegated3, verify_fun, user_state}}
    end
  end

  def wrap_verify_fun({verify_fun, user_state} = existing) when is_function(verify_fun, 4) do
    if verify_fun == (&__MODULE__.verify_fun4/4) do
      existing
    else
      {&__MODULE__.verify_fun4/4, {:delegated4, verify_fun, user_state}}
    end
  end

  def wrap_verify_fun(nil), do: {&__MODULE__.verify_fun/3, :default}

  def wrap_verify_fun(invalid),
    do: {&__MODULE__.verify_fun/3, {:invalid_verify_fun, invalid}}

  @doc false
  def verify_fun(certificate, event, user_state) do
    with :ok <- check_certificate_key(certificate, event) do
      delegate_verify_fun(certificate, event, user_state)
    else
      {:error, reason} -> {:fail, reason}
    end
  end

  @doc false
  def verify_fun4(certificate, der_certificate, event, user_state) do
    with :ok <- check_certificate_key(certificate, event) do
      delegate_verify_fun4(certificate, der_certificate, event, user_state)
    else
      {:error, reason} -> {:fail, reason}
    end
  end

  @doc false
  def compromised_spki_hash?(hash) when is_binary(hash),
    do: MapSet.member?(@compromised_spki_hashes, String.downcase(hash))

  defp tls_option_key({adapter, _adapter_options}), do: tls_option_key(adapter)
  defp tls_option_key(Tesla.Adapter.Gun), do: :tls_opts
  defp tls_option_key(Tesla.Adapter.Hackney), do: :ssl_options
  defp tls_option_key(Tesla.Adapter.Finch), do: :transport_opts
  defp tls_option_key(_adapter), do: nil

  defp check_certificate_key(_certificate, event) when event not in [:valid, :valid_peer],
    do: :ok

  defp check_certificate_key(certificate, _event) do
    try do
      tbs_certificate = otp_certificate(certificate, :tbsCertificate)
      subject_public_key_info = otp_tbs_certificate(tbs_certificate, :subjectPublicKeyInfo)

      spki_der =
        :public_key.pkix_encode(:OTPSubjectPublicKeyInfo, subject_public_key_info, :otp)

      key_hash = :crypto.hash(:sha256, spki_der) |> Base.encode16(case: :lower)

      if compromised_spki_hash?(key_hash),
        do: {:error, :emudhra_compromised_key},
        else: :ok
    rescue
      _error -> {:error, :certificate_key_check_failed}
    catch
      _kind, _reason -> {:error, :certificate_key_check_failed}
    end
  end

  # Preserve OTP's error tuple so TLS can try another path to a trusted root.
  # An untagged failure reason terminates validation instead of retrying.
  defp delegate_verify_fun(_certificate, {:bad_cert, _reason} = failure, :default),
    do: {:fail, failure}

  defp delegate_verify_fun(_certificate, {:extension, _extension}, :default),
    do: {:unknown, :default}

  defp delegate_verify_fun(_certificate, _event, :default), do: {:valid, :default}

  defp delegate_verify_fun(_certificate, _event, {:invalid_verify_fun, _value}),
    do: {:fail, :invalid_tls_verify_fun}

  defp delegate_verify_fun(certificate, event, {:delegated3, verify_fun, user_state}) do
    verify_fun.(certificate, event, user_state)
    |> update_delegate_state(fn next_state -> {:delegated3, verify_fun, next_state} end)
  rescue
    _error -> {:fail, :tls_verify_fun_failed}
  catch
    _kind, _reason -> {:fail, :tls_verify_fun_failed}
  end

  defp delegate_verify_fun(_certificate, _event, _invalid_state),
    do: {:fail, :invalid_tls_verify_state}

  defp delegate_verify_fun4(
         _certificate,
         _der_certificate,
         {:bad_cert, _reason} = failure,
         :default
       ),
       do: {:fail, failure}

  defp delegate_verify_fun4(_certificate, _der_certificate, {:extension, _extension}, :default),
    do: {:unknown, :default}

  defp delegate_verify_fun4(_certificate, _der_certificate, _event, :default),
    do: {:valid, :default}

  defp delegate_verify_fun4(
         _certificate,
         _der_certificate,
         _event,
         {:invalid_verify_fun, _value}
       ),
       do: {:fail, :invalid_tls_verify_fun}

  defp delegate_verify_fun4(
         certificate,
         der_certificate,
         event,
         {:delegated4, verify_fun, user_state}
       ) do
    verify_fun.(certificate, der_certificate, event, user_state)
    |> update_delegate_state(fn next_state -> {:delegated4, verify_fun, next_state} end)
  rescue
    _error -> {:fail, :tls_verify_fun_failed}
  catch
    _kind, _reason -> {:fail, :tls_verify_fun_failed}
  end

  defp delegate_verify_fun4(_certificate, _der_certificate, _event, _invalid_state),
    do: {:fail, :invalid_tls_verify_state}

  defp update_delegate_state({:valid, next_state}, wrap_state),
    do: {:valid, wrap_state.(next_state)}

  defp update_delegate_state({:unknown, next_state}, wrap_state),
    do: {:unknown, wrap_state.(next_state)}

  defp update_delegate_state({:fail, reason}, _wrap_state), do: {:fail, reason}

  defp update_delegate_state(_invalid_result, _wrap_state),
    do: {:fail, :invalid_tls_verify_result}
end

# end of tls_key_blocklist.ex
