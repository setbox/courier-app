defmodule CourierWeb.TemplateLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Templates

  setup :register_and_log_in_user

  setup do
    app = app_fixture(%{name: "PJ Park"})
    %{app: app}
  end

  test "lists templates filtered by app, without a form besides the filter", %{
    conn: conn,
    app: app
  } do
    template = template_fixture(app, %{"code" => "welcome"})
    template_fixture(app_fixture(), %{"code" => "outro"})

    {:ok, lv, html} = live(conn, ~p"/templates")
    assert html =~ "welcome"
    assert html =~ "outro"

    html = lv |> form("#filter_form", filters: %{app_id: app.id}) |> render_change()
    assert html =~ "welcome"
    refute html =~ "outro"

    assert {:ok, _lv, html} =
             lv
             |> element("#template-#{template.id}")
             |> render_click()
             |> follow_redirect(conn, ~p"/templates/#{template}")

    assert html =~ "Olá Ana"
  end

  test "creates a message in its own page", %{conn: conn, app: app} do
    {:ok, lv, _html} = live(conn, ~p"/templates/new?app_id=#{app.id}")

    html =
      lv
      |> form("#template_form", template: %{code: "x", html: "{% for %}", subject: "Oi"})
      |> render_change()

    assert html =~ "Liquid inválido"

    {:ok, _lv, html} =
      lv
      |> form("#template_form",
        template: %{
          app_id: app.id,
          code: "pendency_digest",
          subject: "{{ n }} pendências",
          html: "<p>{{ n }}</p>",
          text: "{{ n }}",
          sample_variables: ~s({"n": 3})
        }
      )
      |> render_submit()
      |> follow_redirect(conn)

    assert html =~ "Template salvo."
    assert html =~ "3 pendências"

    assert Templates.get_template_by_code(app.id, "pendency_digest").sample_variables == %{
             "n" => 3
           }
  end

  test "edits and shows the new version", %{conn: conn, app: app} do
    template = template_fixture(app, %{"code" => "welcome"})

    {:ok, lv, _html} = live(conn, ~p"/templates/#{template}/edit")

    {:ok, _lv, html} =
      lv
      |> form("#template_form", template: %{subject: "Bem-vinda, {{ nome }}"})
      |> render_submit()
      |> follow_redirect(conn, ~p"/templates/#{template}")

    assert html =~ "Bem-vinda, Ana"
    assert html =~ "version-2"
  end

  test "shows the render error of the sample variables", %{conn: conn, app: app} do
    template = template_fixture(app, %{"sample_variables" => %{}})

    {:ok, _lv, html} = live(conn, ~p"/templates/#{template}")
    assert html =~ "A pré-visualização falhou"
  end
end
