defmodule CourierWeb.DashboardLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Emails

  setup :register_and_log_in_user

  setup do
    {environment, _token} = configured_environment_fixture()
    email = email_fixture(environment)
    {:ok, _} = Emails.mark_sent(email, "pm-1", :postmark)
    %{environment: environment}
  end

  test "the top bar opens the other Setbox apps and the portal", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/")

    assert has_element?(lv, ~s{#setbox-app-courier[aria-current="page"]})

    assert has_element?(
             lv,
             ~s{#setbox-app-crm[href="https://crm.setbox.com.br"][target="_blank"]}
           )

    assert has_element?(
             lv,
             ~s{#setbox-app-portal[href="https://portal.setbox.com.br"][target="_blank"]}
           )
  end

  test "is the first page, with totals and the three charts", %{conn: conn} do
    {:ok, lv, html} = live(conn, ~p"/")

    assert html =~ "Painel"
    assert has_element?(lv, "#kpis", "Enviados")
    assert has_element?(lv, "#chart-volume")
    assert has_element?(lv, "#chart-problems")
    assert has_element?(lv, "#chart-providers")
    assert html =~ "Últimos 30 dias, por dia"
    assert has_element?(lv, ~s{button[phx-value-key="postmark"]})
    refute has_element?(lv, ~s{button[phx-value-key="brevo"]})
  end

  test "switches the period and filters by category", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/")

    html = lv |> element("a", "12 meses") |> render_click()
    assert html =~ "Últimos 12 meses, por mês"

    lv |> form("#dashboard_filters", filters: %{category: ["", "marketing"]}) |> render_change()
    assert_patch(lv, ~p"/?#{[category: ["marketing"], period: "12m"]}")
    refute has_element?(lv, ~s{input[value="transactional"][checked]})
    assert has_element?(lv, ~s{input[value="marketing"][checked]})

    lv
    |> form("#dashboard_filters", filters: %{category: ["", "transactional", "marketing"]})
    |> render_change()

    assert_patch(lv, ~p"/?#{[period: "12m"]}")

    lv |> form("#dashboard_filters", filters: %{category: [""]}) |> render_change()
    assert_patch(lv, ~p"/?#{[category: "none", period: "12m"]}")
    refute has_element?(lv, "#dashboard_filters input[checked]")

    lv |> element("a", "30 dias") |> render_click()
    refute has_element?(lv, "#dashboard_filters input[checked]")
  end

  test "picks the app first, then its environment, and counts the sandbox", %{
    conn: conn,
    environment: environment
  } do
    {sandbox, _token} = sandbox_environment_fixture(%{name: "local"})
    {:ok, _} = sandbox |> email_fixture() |> Emails.mark_sent("sandbox-1", :sandbox)

    {:ok, lv, _html} = live(conn, ~p"/")
    assert has_element?(lv, ~s{button[phx-value-key="sandbox"]})
    assert has_element?(lv, "#dashboard_filters option", sandbox.app.name)
    assert has_element?(lv, ~s{select[name="filters[environment_id]"][disabled]})
    assert lv |> element("#kpis") |> render() =~ ">2<"

    lv |> form("#dashboard_filters", filters: %{app_id: environment.app_id}) |> render_change()
    assert_patch(lv, ~p"/?#{[app_id: environment.app_id, period: "30d"]}")
    refute has_element?(lv, ~s{select[name="filters[environment_id]"][disabled]})
    assert has_element?(lv, ~s{option[value="#{environment.id}"]})

    lv
    |> form("#dashboard_filters",
      filters: %{app_id: environment.app_id, environment_id: environment.id}
    )
    |> render_change()

    assert_patch(
      lv,
      ~p"/?#{[app_id: environment.app_id, environment_id: environment.id, period: "30d"]}"
    )
  end

  test "links each day of the charts to its emails", %{conn: conn, environment: environment} do
    today = Courier.Core.Stats.today()
    {:ok, lv, _html} = live(conn, ~p"/?#{[app_id: environment.app_id]}")

    assert lv
           |> element("#chart-volume .chart-band", Calendar.strftime(today, "%d/%m/%Y"))
           |> render() =~ ~r/Enviados:\s*<strong[^>]*>1</

    path =
      ~p"/emails?#{%{"app_id" => environment.app_id, "from_date" => "#{today}T00:00", "to_date" => "#{today}T23:59"}}"

    lv
    |> element("#chart-volume a", Calendar.strftime(today, "%d/%m/%Y"))
    |> render_click()

    assert_redirect(lv, path)

    {:ok, lv, _html} = live(conn, ~p"/")

    lv
    |> element("#chart-volume a", Calendar.strftime(today, "%d/%m/%Y"))
    |> render_click()

    assert_redirect(
      lv,
      ~p"/emails?#{%{"from_date" => "#{today}T00:00", "to_date" => "#{today}T23:59"}}"
    )
  end

  test "shows only the emails of the app in the app dashboard", %{
    conn: conn,
    environment: environment
  } do
    {other, _token} = configured_environment_fixture()
    {:ok, _} = other |> email_fixture() |> Emails.mark_sent("pm-2", :postmark)

    {:ok, lv, _html} = live(conn, ~p"/")
    assert lv |> element("#kpis") |> render() =~ ">2<"

    {:ok, lv, _html} = live(conn, ~p"/apps/#{environment.app_id}")
    assert lv |> element("#kpis") |> render() =~ ">1<"
    refute has_element?(lv, ~s{select[name="filters[app_id]"]})
    refute has_element?(lv, ~s{option[value="#{other.id}"]})

    lv
    |> form("#dashboard_filters", filters: %{environment_id: environment.id})
    |> render_change()

    assert_patch(
      lv,
      ~p"/apps/#{environment.app_id}?#{[environment_id: environment.id, period: "30d"]}"
    )

    lv |> element("a", "7 dias") |> render_click()

    assert_patch(
      lv,
      ~p"/apps/#{environment.app_id}?#{[environment_id: environment.id, period: "7d"]}"
    )
  end

  test "opens only the delivery problems of the day from the problems chart", %{
    conn: conn,
    environment: environment
  } do
    today = Courier.Core.Stats.today()
    email = environment |> email_fixture() |> Courier.Repo.preload(:recipients)
    {:ok, email} = Emails.mark_sent(email, "pm-lost", :postmark)

    email
    |> Ecto.Changeset.change(inserted_at: DateTime.add(email.inserted_at, -3, :day))
    |> Courier.Repo.update!()

    {:ok, _} =
      Emails.apply_postmark_event(environment, %{
        "RecordType" => "Bounce",
        "Type" => "HardBounce",
        "MessageID" => "pm-lost",
        "Email" => "ana@exemplo.com.br"
      })

    {:ok, lv, _html} = live(conn, ~p"/?#{[category: ["transactional"]]}")

    {:ok, lv, _html} =
      lv
      |> element("#chart-problems a", Calendar.strftime(today, "%d/%m/%Y"))
      |> render_click()
      |> follow_redirect(conn)

    assert has_element?(lv, "#filter_form option[value='problem'][selected]")
    assert has_element?(lv, "#filter_form option[value='transactional'][selected]")
    assert has_element?(lv, "#email-#{email.id}", "Não encontrado")
    assert lv |> element("#emails") |> render() |> String.split(~s(id="email-)) |> length() == 2
  end

  test "counts the sandbox in the app dashboard", %{conn: conn, environment: environment} do
    app = Courier.Core.Apps.get_app!(environment.app_id)
    {sandbox, _token} = sandbox_environment_fixture(%{app: app, name: "local"})
    {:ok, _} = sandbox |> email_fixture() |> Emails.mark_sent("sandbox-1", :sandbox)

    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}")
    assert lv |> element("#kpis") |> render() =~ ">2<"
    assert has_element?(lv, ~s{option[value="#{sandbox.id}"]})
    assert has_element?(lv, ~s{button[phx-value-key="sandbox"]})
  end

  test "opens the emails without confirmation from the total", %{
    conn: conn,
    environment: environment
  } do
    delivered = environment |> email_fixture() |> Courier.Repo.preload(:recipients)
    {:ok, _} = Emails.mark_sent(delivered, "pm-ok", :postmark)

    {:ok, _} =
      Emails.apply_postmark_event(environment, %{
        "RecordType" => "Delivery",
        "MessageID" => "pm-ok",
        "Recipient" => "ana@exemplo.com.br"
      })

    {:ok, lv, _html} = live(conn, ~p"/")
    assert has_element?(lv, "#kpis", "Sem confirmação")

    {:ok, lv, _html} =
      lv |> element("#kpis a") |> render_click() |> follow_redirect(conn)

    assert has_element?(lv, "#filter_form option[value='sent'][selected]")
    refute has_element?(lv, "#email-#{delivered.id}")
    assert lv |> element("#emails") |> render() |> String.split(~s(id="email-)) |> length() == 2
  end

  test "hides a series from the legend", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/")

    html = lv |> element(~s{button[phx-value-key="sent"]}) |> render_click()
    assert html =~ ~s{aria-pressed="false"}
  end
end
