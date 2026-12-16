defmodule CourierWeb.FailureLiveTest do
  use CourierWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Courier.MessagingFixtures

  alias Courier.Core.Emails

  setup :register_and_log_in_user

  setup do
    {environment, _token} = configured_environment_fixture()

    failed = email_fixture(environment, %{"subject" => "Fatura recusada"})
    {:ok, _} = Emails.mark_failed(failed, 422, "Inactive recipient", :postmark)

    bounced = email_fixture(environment, %{"subject" => "Endereço inexistente"})

    {:ok, bounced} =
      Emails.mark_sent(Courier.Repo.preload(bounced, :recipients), "pm-b", :postmark)

    {:ok, _} =
      Emails.apply_postmark_event(environment, %{
        "RecordType" => "Bounce",
        "Type" => "HardBounce",
        "MessageID" => bounced.provider_message_id,
        "Email" => "ana@exemplo.com.br",
        "Description" => "User unknown"
      })

    %{environment: environment}
  end

  defp failures_path(environment, query \\ []),
    do: ~p"/apps/#{environment.app_id}/environments/#{environment.id}/falhas?#{query}"

  test "offers every provider in the filter", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, failures_path(environment))

    for provider <- ~w(postmark brevo sandbox),
        do: assert(has_element?(lv, ~s{#failure_filters option[value="#{provider}"]}))
  end

  test "lists failed emails and bounced recipients with counts per type", %{
    conn: conn,
    environment: environment
  } do
    app = Courier.Core.Apps.get_app!(environment.app_id)
    {stage, _token} = configured_environment_fixture(%{app: app, name: "stage"})
    stage_failed = email_fixture(stage, %{"subject" => "De outro ambiente"})
    {:ok, _} = Emails.mark_failed(stage_failed, 422, "Inactive recipient", :postmark)

    {:ok, lv, html} = live(conn, failures_path(environment))

    assert has_element?(lv, "#tab-failures[aria-current='page']")
    assert html =~ "Fatura recusada"
    assert html =~ "Inactive recipient"
    refute html =~ "De outro ambiente"
    assert html =~ "Endereço inexistente"
    assert has_element?(lv, "#type-failed", "1")
    assert has_element?(lv, "#type-not_found", "1")
  end

  test "filters by type and by recipient", %{conn: conn, environment: environment} do
    {:ok, lv, _html} = live(conn, failures_path(environment, type: "not_found"))
    assert has_element?(lv, "#failures", "Endereço inexistente")
    refute has_element?(lv, "#failures", "Fatura recusada")

    {:ok, _lv, html} = live(conn, failures_path(environment, q: "ninguem"))
    assert html =~ "Nenhuma falha no período."
  end
end
