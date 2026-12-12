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

  test "lists and filters emails", %{conn: conn, environment: environment, email: email} do
    {:ok, lv, html} = live(conn, ~p"/apps/#{environment.app_id}/emails")
    assert html =~ email.subject

    html = lv |> form("#filter_form", filters: %{status: "sent"}) |> render_change()
    assert html =~ "Nenhum e-mail encontrado"

    {:ok, _lv, html} =
      live(conn, ~p"/apps/#{environment.app_id}/emails?#{[environment_id: environment.id]}")

    assert html =~ email.subject
  end

  test "shows only the emails of the app and filters by its environments", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    {other, _token} = configured_environment_fixture()
    other_email = email_fixture(other)

    {:ok, lv, _html} = live(conn, ~p"/apps/#{environment.app_id}/emails")
    assert has_element?(lv, "#app-tab-emails[aria-current='page']")
    assert has_element?(lv, "#email-#{email.id}")
    refute has_element?(lv, "#email-#{other_email.id}")
    refute has_element?(lv, "#filter_form option[value='#{other.id}']")

    lv |> form("#filter_form", filters: %{environment_id: environment.id}) |> render_change()
    assert_patch(lv, ~p"/apps/#{environment.app_id}/emails?#{[environment_id: environment.id]}")
    assert has_element?(lv, "#email-#{email.id}")

    {:ok, lv, _html} =
      live(conn, ~p"/apps/#{environment.app_id}/emails?#{[environment_id: other.id]}")

    refute has_element?(lv, "#email-#{other_email.id}")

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

  test "filters by date and time in Brasília time", %{
    conn: conn,
    environment: environment,
    email: email
  } do
    email
    |> Ecto.Changeset.change(inserted_at: ~U[2026-11-21 02:30:45.000000Z])
    |> Courier.Repo.update!()

    visible? = fn from, to ->
      {:ok, lv, _html} =
        live(conn, ~p"/apps/#{environment.app_id}/emails?#{[from_date: from, to_date: to]}")

      has_element?(lv, "#email-#{email.id}")
    end

    assert visible?.("2026-11-20T00:00", "2026-11-20T23:59")
    assert visible?.("2026-11-20T23:30", "2026-11-20T23:30")
    refute visible?.("2026-11-21T00:00", "2026-11-21T23:59")
    refute visible?.("2026-11-20T23:31", "2026-11-20T23:59")

    {:ok, lv, _html} = live(conn, ~p"/apps/#{environment.app_id}/emails")
    lv |> form("#filter_form", filters: %{from_date: "2026-11-21T00:00"}) |> render_change()
    assert_patch(lv, ~p"/apps/#{environment.app_id}/emails?#{[from_date: "2026-11-21T00:00"]}")
    refute has_element?(lv, "#email-#{email.id}")
  end

  test "hides the local environment", %{conn: conn, environment: environment, email: email} do
    app = Apps.get_app!(environment.app_id)
    {local, _token} = configured_environment_fixture(%{app: app, name: "local"})
    local_email = email_fixture(local)

    {:ok, lv, _html} = live(conn, ~p"/apps/#{environment.app_id}/emails?#{[hide_local: "true"]}")
    assert has_element?(lv, "#email-#{email.id}")
    refute has_element?(lv, "#email-#{local_email.id}")

    lv |> form("#filter_form", filters: %{hide_local: "false"}) |> render_change()
    assert_patch(lv, ~p"/apps/#{environment.app_id}/emails")
    assert has_element?(lv, "#email-#{local_email.id}")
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
