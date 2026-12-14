defmodule CourierWeb.ProviderLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Apps

  setup :register_and_log_in_user

  test "lists the global providers in Ajustes", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/providers")

    assert has_element?(lv, "aside a[href='/providers'][aria-current='page']", "Providers")
    assert has_element?(lv, "#provider-postmark", "Ativo")
    assert has_element?(lv, "#provider-brevo", "Ativo")
    assert has_element?(lv, "#provider-sandbox", "Ativo")
    refute has_element?(lv, "a[href='/providers/new']")
  end

  test "inactivates and reactivates a provider for new environments", %{conn: conn} do
    environment = environment_fixture()
    {:ok, lv, _html} = live(conn, ~p"/providers")

    html = lv |> element("#toggle-brevo") |> render_click()
    assert html =~ "não pode ser adicionado a novos ambientes"
    assert has_element?(lv, "#provider-brevo", "Inativo")
    refute :brevo in Apps.available_providers(environment)

    assert {:error, {:live_redirect, %{to: to, flash: %{"error" => message}}}} =
             live(
               conn,
               ~p"/apps/#{environment.app_id}/environments/#{environment.id}/email?provider=brevo"
             )

    assert to == ~p"/apps/#{environment.app_id}/environments/#{environment.id}"
    assert message =~ "inativo"

    lv |> element("#toggle-brevo") |> render_click()
    assert has_element?(lv, "#provider-brevo", "Ativo")
    assert :brevo in Apps.available_providers(environment)
  end

  test "edits the description", %{conn: conn} do
    sandbox = Apps.get_provider_by_adapter(:sandbox)
    {:ok, lv, _html} = live(conn, ~p"/providers/#{sandbox}/edit")

    {:ok, _lv, html} =
      lv
      |> form("#provider_form", provider: %{description: "Só para local e homologação."})
      |> render_submit()
      |> follow_redirect(conn, ~p"/providers")

    assert html =~ "Só para local e homologação."
  end
end
