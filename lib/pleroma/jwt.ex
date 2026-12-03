# Unfathomably BE
# ----------------
# File: jwt.ex
# Purpose: Define claims and signing-key policy for native signed mail links.
# Responsibilities: Preserve audience binding and constrain algorithm/key pairs.
# Does not authenticate API sessions, decode AT Protocol tokens or sign DPoP.
#
# Pleroma: A lightweight social networking server
# Copyright © 2017-2022 Pleroma Authors <https://pleroma.social/>
# SPDX-License-Identifier: AGPL-3.0-only

defmodule Pleroma.JWT do
  use Joken.Config

  @impl true
  def token_config do
    default_claims(skip: [:aud])
    |> add_claim("aud", &Pleroma.Web.Endpoint.url/0, &(&1 == Pleroma.Web.Endpoint.url()))
  end

  @hmac_algorithms ~w(HS256 HS384 HS512)
  @rsa_algorithms ~w(RS256 RS384 RS512 PS256 PS384 PS512)

  # Joken verifies against the configured algorithm, not the token header. Its
  # list configuration can nevertheless pair that algorithm with another key
  # family. Validate at both hooks so every native mail-link entry point gets
  # the same policy, without changing interoperable asymmetric algorithms.
  @impl Joken.Hooks
  def before_sign(_options, {_claims, signer} = input), do: guard_signer(input, signer)

  @impl Joken.Hooks
  def before_verify(_options, {_token, signer} = input), do: guard_signer(input, signer)

  defp guard_signer(input, signer) do
    if compatible_signer?(signer),
      do: {:cont, input},
      else: {:halt, {:error, :invalid_jwt_signer}}
  end

  defp compatible_signer?(%Joken.Signer{alg: algorithm, jwk: %JOSE.JWK{} = jwk}) do
    {_fields, key} = JOSE.JWK.to_map(jwk)
    compatible_key?(algorithm, key)
  rescue
    # Configured key material must not appear in exception or diagnostic data.
    _error -> false
  end

  defp compatible_signer?(_signer), do: false

  defp compatible_key?(algorithm, %{"kty" => "oct", "k" => encoded})
       when algorithm in @hmac_algorithms do
    with {:ok, secret} <- Base.url_decode64(encoded, padding: false),
         true <- byte_size(secret) > 0 do
      # Reject recognizable asymmetric material, including public certificates,
      # rather than turning a public verification key into a shared MAC secret.
      # File encoding marks and newer OpenSSH public-key prefixes do not turn
      # key documents into secrets. Byte mode still permits genuine non-UTF-8
      # symmetric secrets; only recognizable asymmetric documents are refused.
      not Regex.match?(
        ~r"""
        \A[ \t\r\n]*(?:\xEF\xBB\xBF[ \t\r\n]*)?
        (?:
          -----BEGIN[ ][A-Z0-9 ]*(?:KEY|CERTIFICATE)-----
          |ssh-(?:rsa|dss|ed25519)(?:-cert-v01@openssh[.]com)?[ \t]
          |sk-ssh-ed25519(?:-cert-v01)?@openssh[.]com[ \t]
          |(?:sk-)?ecdsa-sha2-
        )
        """x,
        secret
      )
    else
      _error -> false
    end
  end

  defp compatible_key?(algorithm, %{"kty" => "RSA"}) when algorithm in @rsa_algorithms,
    do: true

  defp compatible_key?("ES256", %{"kty" => "EC", "crv" => "P-256"}), do: true
  defp compatible_key?("ES384", %{"kty" => "EC", "crv" => "P-384"}), do: true
  defp compatible_key?("ES512", %{"kty" => "EC", "crv" => "P-521"}), do: true

  defp compatible_key?("EdDSA", %{"kty" => "OKP", "crv" => curve})
       when curve in ["Ed25519", "Ed448"],
       do: true

  defp compatible_key?(algorithm, %{"kty" => "OKP", "crv" => "Ed25519"})
       when algorithm in ["Ed25519", "Ed25519ph"],
       do: true

  defp compatible_key?(algorithm, %{"kty" => "OKP", "crv" => "Ed448"})
       when algorithm in ["Ed448", "Ed448ph"],
       do: true

  defp compatible_key?(_algorithm, _key), do: false
end

# end of jwt.ex
