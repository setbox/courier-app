defmodule CourierWeb.EnvironmentLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Apps

  setup :register_and_log_in_user

  setup do
    %{environment: environment_fixture()}
  end

  defp env_path(environment, suffix \\ ""),
    do: "/apps/#{environment.app_id}/environments/#{environment.id}#{suffix}"

  test "a new environment offers the active providers to add", %{
    conn: conn,
    environment: environment
  } do
    {:ok, lv, html} = live(conn, env_path(environment))
    assert html =~ "Adicione um provider"
    refute has_element?(lv, "#providers [id^='provider-']")
    refute has_element?(lv, "#delete-environment")

    for provider <- ~w(postmark brevo sandbox),
        do: assert(has_element?(lv, "#add-provider option[value='#{provider}']"))

    lv |> form("#add-provider", provider: "sandbox") |> render_submit()
    assert_redirect(lv, env_path(environment, "/email?provider=sandbox"))
  end

  test "generates the token and shows it once", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment))
    lv |> element("#tab-settings") |> render_click()
    assert_patch(lv, env_path(environment, "?aba=configuracoes"))

    html = lv |> element("#regenerate-token") |> render_click()
    [token] = Regex.run(~r/cl_[A-Za-z0-9_-]{40,}/, html)
    assert Apps.get_environment_by_client_token(token).id == environment.id

    {:ok, _lv, html} = live(conn, env_path(environment, "?aba=configuracoes"))
    refute html =~ token
    assert html =~ "cl_…#{String.slice(token, -4, 4)}"
  end

  test "renames the environment", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment, "/edit"))

    {:ok, _lv, html} =
      lv
      |> form("#environment_form", environment: %{name: "produção"})
      |> render_submit()
      |> follow_redirect(conn, env_path(environment))

    assert html =~ "produção"
  end

  test "saves the email config in its own page", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment, "/email"))

    {:ok, _lv, html} =
      lv
      |> form("#config_form",
        channel_config: %{
          server_token: "tok-9876",
          from_email: "a@exemplo.com.br",
          message_stream: "outbound"
        }
      )
      |> render_submit()
      |> follow_redirect(conn, env_path(environment))

    assert html =~ "webhook cadastrado no Postmark"

    {:ok, lv, html} = live(conn, env_path(environment, "/email?provider=postmark"))
    assert html =~ "/webhooks/postmark/#{environment.id}"
    assert html =~ "••••9876"
    refute html =~ "tok-9876"

    refute has_element?(lv, "#register-inbound")
  end

  test "offers to register the webhook again only when it failed", %{conn: conn} do
    {environment, _token} = brevo_environment_fixture()

    environment
    |> Apps.email_config()
    |> Ecto.Changeset.change(brevo_webhook_error: "Brevo: fora do ar")
    |> Courier.Repo.update!()

    {:ok, lv, _html} = live(conn, env_path(environment, "/email?provider=brevo"))
    assert has_element?(lv, "#inbound-error", "Brevo: fora do ar")

    assert lv |> element("#register-inbound", "Tentar de novo") |> render_click() =~
             "Webhook cadastrado no Brevo."

    refute has_element?(lv, "#register-inbound")
    refute has_element?(lv, "#inbound-error")
  end

  test "saves a sandbox config without a token", %{conn: conn, environment: environment} do
    {:ok, lv, html} = live(conn, env_path(environment, "/email?provider=sandbox"))

    refute html =~ "Server API Token"
    refute html =~ "Message stream"

    {:ok, lv, html} =
      lv
      |> form("#config_form", channel_config: %{from_email: "a@exemplo.com.br"})
      |> render_submit()
      |> follow_redirect(conn, env_path(environment))

    assert html =~ "Configuração salva."
    assert has_element?(lv, "#provider-sandbox", "Padrão")

    {:ok, lv, _html} = live(conn, env_path(environment, "/email?provider=sandbox"))
    refute has_element?(lv, "#register-inbound")
  end

  test "saves a Brevo config and shows its webhook", %{conn: conn, environment: environment} do
    {:ok, lv, html} = live(conn, env_path(environment, "/email?provider=brevo"))

    assert html =~ "API Key"
    refute html =~ "Message stream"

    {:ok, lv, html} =
      lv
      |> form("#config_form",
        channel_config: %{server_token: "xkeysib-5555", from_email: "a@exemplo.com.br"}
      )
      |> render_submit()
      |> follow_redirect(conn, env_path(environment))

    assert html =~ "Configuração salva e webhook cadastrado no Brevo."
    assert has_element?(lv, "#provider-brevo", "Padrão")
    refute has_element?(lv, "#provider-postmark")
    assert has_element?(lv, "#add-provider option[value='postmark']")

    {:ok, _lv, html} = live(conn, env_path(environment, "/email"))
    assert html =~ "/webhooks/brevo/#{environment.id}"
  end

  test "configures a second provider and switches to it", %{conn: conn} do
    {environment, _token} = brevo_environment_fixture()
    {:ok, lv, _html} = live(conn, env_path(environment))

    assert has_element?(lv, "#provider-brevo", "Padrão")
    refute has_element?(lv, "#use-brevo")

    {:ok, lv, _html} = live(conn, env_path(environment, "/email?provider=postmark"))

    {:ok, lv, html} =
      lv
      |> form("#config_form", channel_config: %{server_token: "pm-4321"})
      |> render_submit()
      |> follow_redirect(conn, env_path(environment))

    assert html =~ "O ambiente continua enviando pelo Brevo."

    html = lv |> element("#use-postmark") |> render_click()
    assert html =~ "O ambiente agora envia pelo Postmark."
    assert has_element?(lv, "#provider-postmark", "Padrão")
    assert has_element?(lv, "#use-brevo", "Definir como padrão")
    assert Apps.email_config(environment).provider == :postmark
  end

  test "keeps the user on the email page when invalid", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment, "/email"))
    html = lv |> form("#config_form", channel_config: %{from_email: "x"}) |> render_submit()
    assert html =~ "informe o Server API Token do Postmark"
  end

  test "saves the recipient lists in their own page", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment, "/recipients"))

    html =
      lv
      |> form("#recipients_form",
        recipients: %{allowed_recipients: "@setbox.com.br", blocked_recipients: "x"}
      )
      |> render_submit()

    assert html =~ "entradas inválidas: x"

    {:ok, _lv, html} =
      lv
      |> form("#recipients_form",
        recipients: %{allowed_recipients: "@setbox.com.br", blocked_recipients: ""}
      )
      |> render_submit()
      |> follow_redirect(conn, env_path(environment, "?aba=destinatarios"))

    assert html =~ "Listas de destinatários salvas"
    assert html =~ "@setbox.com.br"
  end

  test "sets the client webhook and shows the secret once", %{
    conn: conn,
    environment: environment
  } do
    {:ok, lv, _html} = live(conn, env_path(environment, "/webhook"))

    html =
      lv
      |> form("#webhook_form", environment: %{webhook_url: "https://app.test/hook"})
      |> render_submit()

    assert html =~ "whsec_"
    assert Apps.get_environment(environment.id).webhook_url == "https://app.test/hook"

    {:ok, lv, _html} = live(conn, env_path(environment, "/webhook"))

    {:ok, _lv, html} =
      lv
      |> form("#webhook_form", environment: %{webhook_url: "https://app.test/other"})
      |> render_submit()
      |> follow_redirect(conn, env_path(environment, "?aba=configuracoes"))

    assert html =~ "https://app.test/other"
    refute html =~ "whsec_"
  end

  test "removes a provider that is not the default", %{conn: conn} do
    {environment, _token} = configured_environment_fixture()
    attrs = %{"provider" => "brevo", "server_token" => "xkeysib-1"}
    {:ok, _} = Apps.save_email_config(environment, attrs, "u")
    {:ok, lv, _html} = live(conn, env_path(environment))

    refute has_element?(lv, "#remove-postmark")
    refute has_element?(lv, "#add-provider option[value='brevo']")

    html = lv |> element("#remove-brevo") |> render_click()
    assert html =~ "Brevo removido do ambiente."
    assert html =~ "Remova o webhook deste ambiente no Brevo"
    refute has_element?(lv, "#provider-brevo")
    assert has_element?(lv, "#add-provider option[value='brevo']")
  end

  test "deletes the environment without history", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, env_path(environment, "?aba=configuracoes"))

    {:ok, _lv, html} =
      lv
      |> element("#delete-environment")
      |> render_click()
      |> follow_redirect(conn, ~p"/apps/#{environment.app_id}/environments")

    assert html =~ "Ambiente excluído."
    refute html =~ "Remova o webhook"
    refute Apps.get_environment_with_deleted(environment.id)
  end

  test "asks to remove the webhook of a configured environment never used", %{conn: conn} do
    {environment, _token} = brevo_environment_fixture()
    {:ok, lv, _html} = live(conn, env_path(environment, "?aba=configuracoes"))

    {:ok, _lv, html} =
      lv
      |> element("#delete-environment")
      |> render_click()
      |> follow_redirect(conn, ~p"/apps/#{environment.app_id}/environments")

    assert html =~
             "Remova o webhook deste ambiente no Brevo (/webhooks/brevo/#{environment.id})."
  end

  test "soft deletes the environment with emails and keeps the history", %{conn: conn} do
    {environment, _token} = configured_environment_fixture()
    email = email_fixture(environment)
    {:ok, _} = Courier.Core.Emails.mark_sent(email, "pm-deleted", :postmark)
    {:ok, lv, _html} = live(conn, env_path(environment, "?aba=configuracoes"))

    {:ok, lv, html} =
      lv
      |> element("#delete-environment")
      |> render_click()
      |> follow_redirect(conn, ~p"/apps/#{environment.app_id}/environments")

    assert html =~ "O histórico e as contagens continuam."

    assert html =~
             "Remova o webhook deste ambiente no Postmark (/webhooks/postmark/#{environment.id}), depois da entrega dos últimos e-mails."

    refute has_element?(lv, "#environment-#{environment.id}")

    {:ok, lv, _html} = live(conn, ~p"/emails?#{[app_id: environment.app_id]}")
    assert has_element?(lv, "#email-#{email.id}")
    refute has_element?(lv, "option[value='#{environment.id}']")

    {:ok, lv, _html} = live(conn, ~p"/?#{[app_id: environment.app_id]}")
    assert has_element?(lv, "option[value='#{environment.app_id}'][selected]")
    refute has_element?(lv, "option[value='#{environment.id}']")
    assert has_element?(lv, "#kpis .tabular", "1")

    assert_raise Ecto.NoResultsError, fn -> live(conn, env_path(environment)) end
  end
end
