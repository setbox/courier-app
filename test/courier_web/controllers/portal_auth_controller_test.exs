defmodule CourierWeb.PortalAuthControllerTest do
  use CourierWeb.ConnCase, async: true

  import Courier.Core.AccountsFixtures

  @private_key Base.decode64!("bTV1Bz5Xk9kF86Z4GhORIqGiLcJYKlU5SzJY2w84MI8=")

  defp start_flow(conn) do
    conn = get(conn, ~p"/auth/portal")
    state = get_session(conn, :portal_sso_state)
    {recycle(conn) |> Plug.Test.init_test_session(portal_sso_state: state), state}
  end

  defp token(claims, key \\ @private_key) do
    now = System.os_time(:second)

    payload =
      %{
        "iss" => "https://portal.test",
        "aud" => "courier",
        "iat" => now,
        "exp" => now + 60,
        "jti" => "id-unico"
      }
      |> Map.merge(claims)
      |> Jason.encode!()

    signed = "v1." <> Base.url_encode64(payload, padding: false)
    signature = :crypto.sign(:eddsa, :none, signed, [key, :ed25519])
    signed <> "." <> Base.url_encode64(signature, padding: false)
  end

  test "sends to the portal with the state", %{conn: conn} do
    conn = get(conn, ~p"/auth/portal")
    state = get_session(conn, :portal_sso_state)

    assert redirected_to(conn) == "https://portal.test/sso/courier?state=#{state}"
  end

  test "signs in an existing user with a valid token", %{conn: conn} do
    user = user_fixture()
    {conn, state} = start_flow(conn)

    conn =
      get(conn, ~p"/auth/portal/callback", %{
        token: token(%{"sub" => user.email, "nonce" => state})
      })

    assert redirected_to(conn) == ~p"/"
    assert get_session(conn, :user_token)
    refute get_session(conn, :portal_sso_state)
  end

  test "refuses a user that does not exist in the Courier", %{conn: conn} do
    {conn, state} = start_flow(conn)

    conn =
      get(conn, ~p"/auth/portal/callback", %{
        token: token(%{"sub" => "ninguem@setbox.com.br", "nonce" => state})
      })

    assert redirected_to(conn) == ~p"/login"
    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "Não há acesso"
    refute get_session(conn, :user_token)
  end

  test "refuses a token for another state, audience, issuer or key", %{conn: conn} do
    user = user_fixture()
    other_key = :crypto.strong_rand_bytes(32)

    for claims_or_key <- [
          {%{"nonce" => "outro-estado"}, @private_key},
          {%{"aud" => "one"}, @private_key},
          {%{"iss" => "https://falso.test"}, @private_key},
          {%{}, other_key}
        ] do
      {claims, key} = claims_or_key
      {flow, state} = start_flow(conn)
      claims = Map.merge(%{"sub" => user.email, "nonce" => state}, claims)

      result = get(flow, ~p"/auth/portal/callback", %{token: token(claims, key)})

      assert redirected_to(result) == ~p"/login"
      refute get_session(result, :user_token)
    end
  end

  test "refuses an expired token", %{conn: conn} do
    user = user_fixture()
    {conn, state} = start_flow(conn)
    past = System.os_time(:second) - 120

    conn =
      get(conn, ~p"/auth/portal/callback", %{
        token: token(%{"sub" => user.email, "nonce" => state, "iat" => past, "exp" => past + 60})
      })

    assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "expirou"
    refute get_session(conn, :user_token)
  end

  test "refuses a token without a flow started in this browser", %{conn: conn} do
    user = user_fixture()

    conn =
      get(conn, ~p"/auth/portal/callback", %{token: token(%{"sub" => user.email, "nonce" => "x"})})

    assert redirected_to(conn) == ~p"/login"
    refute get_session(conn, :user_token)
  end

  test "refuses a replayed token, since the state is used once", %{conn: conn} do
    user = user_fixture()
    {conn, state} = start_flow(conn)
    token = token(%{"sub" => user.email, "nonce" => state})

    first = get(conn, ~p"/auth/portal/callback", %{token: token})
    assert redirected_to(first) == ~p"/"

    replay =
      build_conn()
      |> Plug.Test.init_test_session(%{})
      |> get(~p"/auth/portal/callback", %{token: token})

    assert redirected_to(replay) == ~p"/login"
    refute get_session(replay, :user_token)
  end
end
