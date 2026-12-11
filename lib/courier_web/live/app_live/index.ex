defmodule CourierWeb.AppLive.Index do
  use CourierWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    case socket.assigns.nav_apps do
      [app | _] -> {:ok, push_navigate(socket, to: ~p"/apps/#{app}")}
      [] -> {:ok, assign(socket, :page_title, "Aplicações")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:apps}
      apps={@nav_apps}
    >
      <.header>
        Aplicações
        <:subtitle>Cada aplicação é um sistema que envia mensagens pelo Courier.</:subtitle>
        <:novo>
          <.button variant="primary" navigate={~p"/apps/new"}>Nova aplicação</.button>
        </:novo>
      </.header>

      <.empty_state icon="ti-apps" title="Nenhuma aplicação cadastrada.">
        Use Nova aplicação para cadastrar a primeira, com os ambientes e o token de envio.
      </.empty_state>
    </Layouts.app>
    """
  end
end
