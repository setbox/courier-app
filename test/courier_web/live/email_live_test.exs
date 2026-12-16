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

  test "shows and filters by the delivery situation", %{conn: conn, environment: environment} do
    email = fn message_id ->
      email = environment |> email_fixture() |> Courier.Repo.preload(:recipients)
      {:ok, email} = Emails.mark_sent(email, message_id, :postmark)
      email
    end

    event = fn message_id, attrs ->
      payload = %{
        "MessageID" => message_id,
        "Recipient" => "ana@exemplo.com.br",
        "Email" => "ana@exemplo.com.br"
      }

      {:ok, _} = Emails.apply_postmark_event(environment, Map.merge(payload, attrs))
    end

    accepted = email.("pm-accepted")
    delivered = email.("pm-delivered")
    event.("pm-delivered", %{"RecordType" => "Delivery"})
    not_found = email.("pm-not-found")
    event.("pm-not-found", %{"RecordType" => "Bounce", "Type" => "HardBounce"})
    bounced = email.("pm-bounced")
    event.("pm-bounced", %{"RecordType" => "Bounce", "Type" => "Blocked"})
    spam = email.("pm-spam")
    event.("pm-spam", %{"RecordType" => "SpamComplaint"})
    {:ok, failed} = environment |> email_fixture() |> Emails.mark_failed(422, "não", :postmark)
    {sandbox, _token} = sandbox_environment_fixture()
    {:ok, kept} = sandbox |> email_fixture() |> Emails.mark_sent("sandbox-1", :sandbox)

    {:ok, lv, _html} = live(conn, ~p"/emails")

    for {item, label} <- [
          {accepted, "Enviado"},
          {delivered, "Entregue"},
          {not_found, "Não encontrado"},
          {bounced, "Devolvido"},
          {spam, "Marcado como spam"},
          {failed, "Falhou"},
          {kept, "Entregue"}
        ],
        do: assert(has_element?(lv, "#email-#{item.id}", label))

    all = [accepted, delivered, not_found, bounced, spam, failed, kept]

    for {status, expected} <- [
          {"sent", [accepted]},
          {"delivered", [delivered, kept]},
          {"problem", [not_found, bounced, spam, failed]},
          {"not_found", [not_found]},
          {"bounced", [bounced]},
          {"spam", [spam]},
          {"failed", [failed]}
        ] do
      {:ok, lv, _html} = live(conn, ~p"/emails?#{[status: status]}")
      shown = Enum.filter(all, &has_element?(lv, "#email-#{&1.id}"))
      assert Enum.map(shown, & &1.id) == for(e <- all, e in expected, do: e.id)
    end
  end

  test "filters an email with mixed problems by the situation it shows", %{
    conn: conn,
    environment: environment
  } do
    email =
      environment
      |> email_fixture(%{"to" => ["ana@exemplo.com.br", "bia@exemplo.com.br"]})
      |> Courier.Repo.preload(:recipients)

    {:ok, email} = Emails.mark_sent(email, "pm-mixed", :postmark)

    for {address, type} <- [
          {"ana@exemplo.com.br", "HardBounce"},
          {"bia@exemplo.com.br", "Blocked"}
        ] do
      {:ok, _} =
        Emails.apply_postmark_event(environment, %{
          "RecordType" => "Bounce",
          "Type" => type,
          "MessageID" => "pm-mixed",
          "Email" => address
        })
    end

    for {status, shown?} <- [
          {"problem", true},
          {"not_found", true},
          {"bounced", false},
          {"sent", false}
        ] do
      {:ok, lv, _html} = live(conn, ~p"/emails?#{[status: status]}")
      assert has_element?(lv, "#email-#{email.id}", "Não encontrado") == shown?
      assert has_element?(lv, "#email-#{email.id}") == shown?
    end
  end

  test "hides the local environment when asked", %{conn: conn, email: email} do
    {local, _token} = configured_environment_fixture(%{name: "local"})
    local_email = email_fixture(local)

    {:ok, lv, _html} = live(conn, ~p"/emails")
    assert has_element?(lv, "#email-#{local_email.id}")

    lv |> form("#filter_form", filters: %{hide_local: "true"}) |> render_change()
    refute has_element?(lv, "#email-#{local_email.id}")
    assert has_element?(lv, "#email-#{email.id}")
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
