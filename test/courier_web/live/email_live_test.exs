defmodule CourierWeb.EmailLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.{Apps, Emails}

  setup :register_and_log_in_user

  setup do
    {environment, _token} = configured_environment_fixture()
    %{environment: environment, email: email_fixture(environment)}
  end

  defp emails_path(environment, query \\ []),
    do: ~p"/apps/#{environment.app_id}/environments/#{environment.id}/emails?#{query}"

  test "lists and filters emails", %{conn: conn, environment: environment, email: email} do
    {:ok, lv, html} = live(conn, emails_path(environment))
    assert html =~ email.subject

    html = lv |> form("#filter_form", filters: %{status: "sent"}) |> render_change()
    assert html =~ "Nenhum e-mail encontrado"
    assert_patch(lv, emails_path(environment, status: "sent"))
  end

  test "shows only the emails of the environment", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    app = Apps.get_app!(environment.app_id)
    {stage, _token} = configured_environment_fixture(%{app: app, name: "stage"})
    stage_email = email_fixture(stage)
    {other, _token} = configured_environment_fixture()
    other_email = email_fixture(other)

    {:ok, lv, _html} = live(conn, emails_path(environment))
    assert has_element?(lv, "#tab-emails[aria-current='page']")
    assert has_element?(lv, "#email-#{email.id}")
    refute has_element?(lv, "#email-#{stage_email.id}")
    refute has_element?(lv, "#filter_form select[name='filters[environment_id]']")

    lv |> element("#email-#{email.id}") |> render_click()
    assert_redirect(lv, ~p"/apps/#{environment.app_id}/emails/#{email}")

    assert_raise Ecto.NoResultsError, fn -> live(conn, emails_path(%{other | app_id: app.id})) end

    assert_raise Ecto.NoResultsError, fn ->
      live(conn, ~p"/apps/#{environment.app_id}/emails/#{other_email}")
    end
  end

  test "lists the emails of all apps and filters by app and environment", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    {other, _token} = configured_environment_fixture()
    other_email = email_fixture(other)

    {:ok, lv, _html} = live(conn, ~p"/emails")
    assert has_element?(lv, "#email-#{email.id}")
    assert has_element?(lv, "#email-#{other_email.id}")
    assert has_element?(lv, "#filter_form select[name='filters[environment_id]'][disabled]")

    lv |> form("#filter_form", filters: %{app_id: environment.app_id}) |> render_change()
    assert_patch(lv, ~p"/emails?#{[app_id: environment.app_id]}")
    assert has_element?(lv, "#email-#{email.id}")
    refute has_element?(lv, "#email-#{other_email.id}")

    lv
    |> form("#filter_form",
      filters: %{app_id: environment.app_id, environment_id: environment.id}
    )
    |> render_change()

    assert_patch(
      lv,
      ~p"/emails?#{[app_id: environment.app_id, environment_id: environment.id]}"
    )

    lv |> element("#email-#{email.id}") |> render_click()
    assert_redirect(lv, ~p"/apps/#{environment.app_id}/emails/#{email}")
  end

  test "lists sandbox emails with the others", %{conn: conn, email: email} do
    {sandbox, _token} = sandbox_environment_fixture(%{name: "local"})
    kept = email_fixture(sandbox)

    {:ok, lv, _html} = live(conn, ~p"/emails")
    assert has_element?(lv, "#email-#{email.id}")
    assert has_element?(lv, "#email-#{kept.id}")
    assert has_element?(lv, "#filter_form option", sandbox.app.name)
  end

  test "keeps an app without environments selected in the filter", %{conn: conn} do
    app = app_fixture()

    {:ok, lv, _html} = live(conn, ~p"/emails?#{[app_id: app.id]}")
    assert has_element?(lv, "#filter_form option[selected]", app.name)

    lv |> form("#filter_form", filters: %{status: "sent"}) |> render_change()
    assert_patch(lv, ~p"/emails?#{[app_id: app.id, status: "sent"]}")
  end

  test "filters by date and time in Brasília time", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    email
    |> Ecto.Changeset.change(inserted_at: ~U[2026-11-21 02:30:45.000000Z])
    |> Courier.Repo.update!()

    visible? = fn from, to ->
      {:ok, lv, _html} = live(conn, emails_path(environment, from_date: from, to_date: to))

      has_element?(lv, "#email-#{email.id}")
    end

    assert visible?.("2026-11-20T00:00", "2026-11-20T23:59")
    assert visible?.("2026-11-20T23:30", "2026-11-20T23:30")
    refute visible?.("2026-11-21T00:00", "2026-11-21T23:59")
    refute visible?.("2026-11-20T23:31", "2026-11-20T23:59")

    {:ok, lv, _html} = live(conn, emails_path(environment))
    lv |> form("#filter_form", filters: %{from_date: "2026-11-21T00:00"}) |> render_change()
    assert_patch(lv, emails_path(environment, from_date: "2026-11-21T00:00"))
    refute has_element?(lv, "#email-#{email.id}")
  end

  test "shows the detail, the body and redelivers a webhook", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    {:ok, _env, _secret} =
      Apps.update_webhook(environment, %{
        "webhook_url" => "https://app.test/hook",
        "webhook_events" => ["sent", "failed", "delivery"]
      })

    {:ok, _} = Emails.mark_sent(email, "pm-1")

    {:ok, lv, html} = live(conn, ~p"/apps/#{environment.app_id}/emails/#{email}")
    assert html =~ "ana@exemplo.com.br"
    assert html =~ "Enviado ao provider"
    refute has_element?(lv, "#email-body")

    html = lv |> element("#deliveries button", "Reenviar") |> render_click()
    assert html =~ "Reenvio agendado"

    lv |> element("#tab-preview") |> render_click()
    assert_patch(lv, ~p"/apps/#{environment.app_id}/emails/#{email}?aba=visualizacao")
    assert has_element?(lv, "#email-body iframe")
    refute has_element?(lv, "#deliveries")

    html = lv |> element(~s{button[phx-value-view="text"]}) |> render_click()
    assert html =~ "Olá"
    refute has_element?(lv, "#email-body iframe")

    lv |> element(~s{button[phx-value-view="html"]}) |> render_click()
    assert lv |> element(~s{button[phx-value-width="mobile"]}) |> render_click() =~ "w-[375px]"
  end

  test "marks an email kept by the sandbox", %{conn: conn} do
    {environment, _token} = sandbox_environment_fixture()
    email = email_fixture(environment)
    {:ok, _} = Emails.mark_sent(email, "sandbox-1")

    {:ok, lv, _html} = live(conn, ~p"/apps/#{environment.app_id}/emails/#{email}")
    assert has_element?(lv, "#sandbox-notice")

    {:ok, lv, _html} =
      live(conn, ~p"/apps/#{environment.app_id}/emails/#{email_fixture(environment)}")

    refute has_element?(lv, "#sandbox-notice")
  end
end
