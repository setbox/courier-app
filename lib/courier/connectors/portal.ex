defmodule Courier.Connectors.Portal do
  @audience "courier"
  @version "v1"
  @clock_skew_seconds 30

  def configured? do
    is_binary(config()[:url]) and is_binary(config()[:public_key]) and config()[:public_key] != ""
  end

  def authorize_url(state) when is_binary(state) do
    base_url() <> "/sso/" <> @audience <> "?" <> URI.encode_query(%{state: state})
  end

  def verify(token, nonce) when is_binary(token) and is_binary(nonce) do
    with [@version, payload, signature] <- String.split(token, "."),
         {:ok, signature} <- Base.url_decode64(signature, padding: false),
         true <- signed?(@version <> "." <> payload, signature),
         {:ok, json} <- Base.url_decode64(payload, padding: false),
         {:ok, claims} <- Jason.decode(json),
         :ok <- check_claims(claims, nonce) do
      {:ok, claims["sub"]}
    else
      {:error, reason} when is_atom(reason) -> {:error, reason}
      _ -> {:error, :invalid_token}
    end
  end

  def verify(_token, _nonce), do: {:error, :invalid_token}

  defp check_claims(
         %{
           "iss" => iss,
           "aud" => aud,
           "sub" => sub,
           "nonce" => token_nonce,
           "iat" => iat,
           "exp" => exp
         },
         nonce
       )
       when is_binary(sub) and is_binary(token_nonce) and is_integer(iat) and is_integer(exp) do
    now = System.os_time(:second)

    cond do
      iss != base_url() or aud != @audience -> {:error, :invalid_token}
      not Plug.Crypto.secure_compare(token_nonce, nonce) -> {:error, :invalid_token}
      exp < now or iat > now + @clock_skew_seconds -> {:error, :expired}
      true -> :ok
    end
  end

  defp check_claims(_claims, _nonce), do: {:error, :invalid_token}

  defp signed?(message, signature) do
    case Base.decode64(config()[:public_key] || "") do
      {:ok, public_key} ->
        :crypto.verify(:eddsa, :none, message, signature, [public_key, :ed25519])

      :error ->
        false
    end
  end

  defp base_url, do: String.trim_trailing(config()[:url], "/")

  defp config, do: Application.get_env(:courier, :portal, [])
end
