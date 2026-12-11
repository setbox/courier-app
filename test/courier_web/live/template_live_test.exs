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

  test "lists only the templates of the app, without a form", %{
    conn: conn,
    app: app
  } do
    template = template_fixture(app, %{"code" => "welcome"})
    other = template_fixture(app_fixture(), %{"code" => "outro"})

    {:ok, lv, html} = live(conn, ~p"/apps/#{app}/templates")
    assert html =~ "welcome"
    refute html =~ "outro"
    refute html =~ "<form"

    assert_raise Ecto.NoResultsError, fn ->
      live(conn, ~p"/apps/#{app}/templates/#{other}")
    end

    assert {:ok, _lv, html} =
             lv
             |> element("#template-#{template.id}")
             |> render_click()
             |> follow_redirect(conn, ~p"/apps/#{app}/templates/#{template}")

    assert html =~ "Variáveis de exemplo"

    {:ok, _lv, html} = live(conn, ~p"/apps/#{app}/templates/#{template}?aba=visualizacao")
    assert html =~ "Olá Ana"
  end

  test "creates a message in its own page", %{conn: conn, app: app} do
    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}/templates/new")

    html =
      lv
      |> form("#template_form", template: %{code: "x", html: "{% for %}", subject: "Oi"})
      |> render_change()

    assert html =~ "Liquid inválido"

    {:ok, _lv, html} =
      lv
      |> form("#template_form",
        template: %{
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

    template = Templates.get_template_by_code(app.id, "pendency_digest")
    assert template.sample_variables == %{"n" => 3}

    {:ok, _lv, html} = live(conn, ~p"/apps/#{app}/templates/#{template}?aba=visualizacao")
    assert html =~ "3 pendências"
  end

  test "edits and shows the new version", %{conn: conn, app: app} do
    template = template_fixture(app, %{"code" => "welcome"})

    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}/templates/#{template}/edit")

    {:ok, _lv, html} =
      lv
      |> form("#template_form", template: %{subject: "Bem-vinda, {{ nome }}"})
      |> render_submit()
      |> follow_redirect(conn, ~p"/apps/#{app}/templates/#{template}")

    assert html =~ "version-2"

    {:ok, _lv, html} = live(conn, ~p"/apps/#{app}/templates/#{template}?aba=visualizacao")
    assert html =~ "Bem-vinda, Ana"
  end

  test "switches tabs and previews with edited variables", %{conn: conn, app: app} do
    template = template_fixture(app, %{"code" => "welcome"})

    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}/templates/#{template}")
    assert has_element?(lv, "#versions")
    refute has_element?(lv, "#template-preview")

    lv |> element("#tab-preview") |> render_click()
    assert_patch(lv, ~p"/apps/#{app}/templates/#{template}?aba=visualizacao")
    assert has_element?(lv, "#template-preview iframe")
    refute has_element?(lv, "#versions")

    lv |> element("#toggle-variables") |> render_click()

    html = lv |> form("#variables_form", %{variables: "["}) |> render_change()
    assert html =~ "JSON inválido"

    lv |> form("#variables_form", %{variables: ~s({"nome": "Bia"})}) |> render_change()
    assert lv |> element("#preview-subject") |> render() =~ "Bia"

    lv |> element("#variables_form button", "Voltar às de exemplo") |> render_click()
    assert lv |> element("#preview-subject") |> render() =~ "Ana"
  end

  test "shows the render error of the sample variables", %{conn: conn, app: app} do
    template = template_fixture(app, %{"sample_variables" => %{}})

    {:ok, _lv, html} = live(conn, ~p"/apps/#{app}/templates/#{template}?aba=visualizacao")
    assert html =~ "A pré-visualização falhou"
  end
end
