defmodule CourierWeb.BrevoWebhookController do
  use CourierWeb, :controller

  require Logger

  alias Courier.Core.{Apps, Emails}
  alias Courier.Incidents
  alias CourierWeb.InboundAuth

  def create(conn, %{"environment_id" => environment_id} = params) do
    with %{} = environment <- Apps.get_environment_with_deleted(environment_id),
         %{} = config <- Apps.email_config(environment, :brevo),
         :ok <- InboundAuth.authenticate(conn, config) do
      case Emails.apply_brevo_event(environment, Map.delete(params, "environment_id")) do
        {:ok, _} ->
          json(conn, %{received: true})

        {:error, reason} ->
          Logger.error("brevo webhook not applied: #{inspect(reason)}")

          Incidents.report("brevo.event_not_applied", reason, environment_id: environment.id)

          json(conn, %{received: true, ignored: true})
      end
    else
      _ -> conn |> put_status(:unauthorized) |> json(%{error: "unauthorized"})
    end
  end
end
