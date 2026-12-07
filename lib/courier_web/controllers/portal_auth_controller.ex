defmodule CourierWeb.PortalAuthController do
  use CourierWeb, :controller

  alias Courier.Connectors.Portal
  alias Courier.Core.Accounts
  alias CourierWeb.UserAuth

  @state_key :portal_sso_state

  def request(conn, _params) do
    if Portal.configured?() do
      state = Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)

      conn
      |> put_session(@state_key, state)
      |> redirect(external: Portal.authorize_url(state))
    else
      failed(conn, "A entrada pelo portal está indisponível agora.")
    end
  end

  def callback(conn, %{"token" => token}) do
    expected = get_session(conn, @state_key)
    conn = delete_session(conn, @state_key)

    with true <- is_binary(expected),
         {:ok, email} <- Portal.verify(token, expected),
         {:ok, user} <- Accounts.get_user_for_sign_in(email) do
      UserAuth.log_in_user(conn, user)
    else
      {:error, :not_found} ->
        failed(conn, "Não há acesso para esta conta no Courier. Fale com o administrador.")

      {:error, :expired} ->
        failed(conn, "O acesso pelo portal expirou. Abra o Courier pelo portal de novo.")

      _ ->
        failed(conn, "Não deu para confirmar a entrada pelo portal.")
    end
  end

  def callback(conn, _params) do
    failed(conn, "Não deu para confirmar a entrada pelo portal.")
  end

  defp failed(conn, message) do
    conn
    |> put_flash(:error, message)
    |> redirect(to: ~p"/login")
  end
end
