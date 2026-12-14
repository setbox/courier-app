defmodule CourierWeb.ProviderLive.Index do
  use CourierWeb, :live_view

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Providers")
     |> assign_providers()}
  end

  @impl true
  def handle_event("toggle", %{"id" => id}, socket) do
    provider = Apps.get_provider!(id)
    {:ok, provider} = Apps.set_provider_active(provider, !provider.active)

    {:noreply,
     socket
     |> assign_providers()
     |> put_flash(:info, toggled_message(provider))}
  end

  defp assign_providers(socket) do
    socket
    |> assign(:providers, Apps.list_providers())
    |> assign(:unregistered, Apps.unregistered_adapters())
  end

  defp toggled_message(%{active: true, adapter: adapter}),
    do: "#{ChannelConfig.provider_label(adapter)} ativo: já pode ser adicionado aos ambientes."

  defp toggled_message(%{adapter: adapter}),
    do:
      "#{ChannelConfig.provider_label(adapter)} inativo: não pode ser adicionado a novos ambientes. Quem já usa continua enviando."

  defp toggle_confirm(%{active: true, adapter: adapter}),
    do:
      "O #{ChannelConfig.provider_label(adapter)} deixa de aparecer para novos ambientes. Os ambientes que já usam continuam enviando. Inativar?"

  defp toggle_confirm(_provider), do: nil

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:providers}>
      <.header>
        Providers
        <:subtitle>
          Os providers que os ambientes podem usar. A credencial fica em cada ambiente.
        </:subtitle>
        <:novo :if={@unregistered != []}>
          <.button variant="primary" navigate={~p"/providers/new"}>Novo provider</.button>
        </:novo>
      </.header>

      <.empty_state
        :if={@providers == []}
        icon="ti-plug-connected"
        title="Nenhum provider cadastrado."
      >
        Cadastre um provider para os ambientes poderem enviar.
      </.empty_state>

      <.card :if={@providers != []} id="providers">
        <div
          :for={provider <- @providers}
          id={"provider-#{provider.adapter}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-3 border-t border-base-300 p-4 first:border-t-0"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-1">
            <div class="flex flex-wrap items-center gap-2">
              <h2 class="font-semibold">{ChannelConfig.provider_label(provider.adapter)}</h2>
              <.pilula :if={provider.active} estado={:ok}>Ativo</.pilula>
              <.pilula :if={!provider.active} estado={:neutro}>Inativo</.pilula>
            </div>
            <p class="text-sm text-neutral">{provider.description}</p>
          </div>
          <div class="flex flex-wrap gap-2">
            <.button id={"edit-#{provider.adapter}"} navigate={~p"/providers/#{provider}/edit"}>
              Editar
            </.button>
            <.button
              id={"toggle-#{provider.adapter}"}
              phx-click="toggle"
              phx-value-id={provider.id}
              data-confirm={toggle_confirm(provider)}
            >
              {if provider.active, do: "Inativar", else: "Reativar"}
            </.button>
          </div>
        </div>
      </.card>
    </Layouts.app>
    """
  end
end
