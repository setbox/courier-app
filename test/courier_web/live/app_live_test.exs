defmodule CourierWeb.AppLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Apps

  setup :register_and_log_in_user

  test "requires login" do
    assert {:error, {:redirect, %{to: "/login"}}} = live(build_conn(), ~p"/")
  end

  test "opens the first app of the list", %{conn: conn} do
    app_fixture(name: "Beta")
    first = app_fixture(name: "Alfa")

    assert {:error, {:live_redirect, %{to: to}}} = live(conn, ~p"/apps")
    assert to == ~p"/apps/#{first}"

    {:ok, lv, html} = live(conn, to)
    refute html =~ "<form"

    assert {:ok, _lv, html} =
             lv |> element("#new-app") |> render_click() |> follow_redirect(conn, ~p"/apps/new")

    assert html =~ "app_form"
  end

  test "without apps shows how to create the first one", %{conn: conn} do
    {:ok, lv, html} = live(conn, ~p"/apps")

    assert html =~ "Nenhuma aplicação cadastrada."
    assert has_element?(lv, "a[href='/apps/new']", "Nova aplicação")
  end

  test "creates an app in its own page", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/apps/new")

    html = lv |> form("#app_form", app: %{name: ""}) |> render_change()
    assert html =~ "não pode ficar em branco"

    {:ok, _lv, html} =
      lv
      |> form("#app_form", app: %{name: "Jayio"})
      |> render_submit()
      |> follow_redirect(conn)

    assert html =~ "Jayio"
    assert html =~ "Novo ambiente"
    refute html =~ "<form"
  end

  test "renames an app", %{conn: conn} do
    app = app_fixture(name: "Antigo")
    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}/edit")

    {:ok, _lv, html} =
      lv
      |> form("#app_form", app: %{name: "Novo nome"})
      |> render_submit()
      |> follow_redirect(conn, ~p"/apps/#{app}")

    assert html =~ "Novo nome"
    assert Apps.get_app!(app.id).slug == app.slug
  end

  test "creates an environment in its own page", %{conn: conn} do
    app = app_fixture()
    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}/environments/new")

    {:ok, _lv, html} =
      lv
      |> form("#environment_form", environment: %{name: "prod"})
      |> render_submit()
      |> follow_redirect(conn)

    assert html =~ "Configure um provider"
    refute html =~ "<form"
  end

  test "lists the environments with the default provider and opens their emails", %{conn: conn} do
    {brevo, _token} = brevo_environment_fixture()
    app = Apps.get_app!(brevo.app_id)
    local = environment_fixture(%{app: app, name: "local"})

    {:ok, lv, _html} = live(conn, ~p"/apps/#{app}")
    assert has_element?(lv, "#environment-#{brevo.id}", "Brevo")
    assert has_element?(lv, "#environment-#{local.id}", "sem provider")

    lv |> element("#environment-#{brevo.id}") |> render_click()
    assert_redirect(lv, ~p"/apps/#{app}/environments/#{brevo}/emails")
  end

  test "the side menu lists the apps and each app opens its tabs", %{conn: conn} do
    app = app_fixture()
    other = app_fixture()

    {:ok, lv, _html} = live(conn, ~p"/")
    refute has_element?(lv, "aside")
    assert has_element?(lv, "nav[aria-label='Áreas'] a[href='/apps']", "Aplicações")

    {:ok, lv, _html} = live(conn, ~p"/apps/new")
    assert has_element?(lv, "aside a[href='/apps/#{app.id}']", app.name)
    assert has_element?(lv, "aside a[href='/apps/#{other.id}']", other.name)
    refute has_element?(lv, "aside a[aria-current]")

    for {tab, path} <- [
          environments: ~p"/apps/#{app}",
          templates: ~p"/apps/#{app}/templates"
        ] do
      {:ok, lv, _html} = live(conn, path)
      assert has_element?(lv, "#app-tab-#{tab}[href='#{path}'][aria-current='page']")
      assert has_element?(lv, "aside a[href='/apps/#{app.id}'][aria-current='page']")
    end
  end
end
