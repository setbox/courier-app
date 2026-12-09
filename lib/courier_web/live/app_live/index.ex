defmodule CourierWeb.AppLive.Index do
  use CourierWeb, :live_view

  alias Courier.Core.Apps

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Aplicações")
     |> assign(:apps, Apps.list_apps())}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:apps}>
      <.header>
        Aplicações
        <:subtitle>Cada aplicação é um sistema que envia mensagens pelo Courier.</:subtitle>
        <:novo>
          <.button variant="primary" navigate={~p"/apps/new"}>Nova aplicação</.button>
        </:novo>
      </.header>

      <.empty_state :if={@apps == []} icon="ti-apps" title="Nenhuma aplicação cadastrada.">
        Use Nova aplicação para cadastrar a primeira, com os ambientes e o token de envio.
      </.empty_state>

      <.card :if={@apps != []} id="apps">
        <.link
          :for={app <- @apps}
          id={"app-#{app.id}"}
          navigate={~p"/apps/#{app}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-0.5">
            <span class="text-sm font-semibold">{app.name}</span>
            <p class="text-xs text-neutral"><code>{app.slug}</code></p>
          </div>
          <span class="text-sm text-neutral">{environment_names(app)}</span>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>
    </Layouts.app>
    """
  end

  defp environment_names(%{environments: []}), do: "nenhum ambiente"

  defp environment_names(%{environments: environments}),
    do: Enum.map_join(environments, ", ", & &1.name)
end
