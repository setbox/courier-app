defmodule CourierWeb.ProviderLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  @impl true
  def mount(%{"app_id" => app_id, "provider" => param}, _session, socket) do
    app = Apps.get_app!(app_id)

    provider =
      Enum.find(ChannelConfig.providers(), &(Atom.to_string(&1) == param)) ||
        raise Ecto.NoResultsError, queryable: ChannelConfig

    {:ok,
     socket
     |> assign(:page_title, ChannelConfig.provider_label(provider))
     |> assign(:app, app)
     |> assign(:provider, provider)
     |> assign(:environments, Apps.list_environments_using(provider, app))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:apps}
      apps={@nav_apps}
      app={@app}
    >
      <.back_link navigate={~p"/apps/#{@app}/providers"}>Providers</.back_link>

      <.header>
        {ChannelConfig.provider_label(@provider)}
        <:subtitle>{ChannelConfig.provider_description(@provider)}</:subtitle>
      </.header>

      <.empty_state
        :if={@environments == []}
        icon="ti-server"
        title="Nenhum ambiente usa este provider."
      >
        Escolha o provider na configuração de e-mail do ambiente.
      </.empty_state>

      <.card :if={@environments != []} id="environments">
        <.link
          :for={environment <- @environments}
          id={"environment-#{environment.id}"}
          navigate={~p"/apps/#{@app}/environments/#{environment}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-0.5">
            <span class="text-sm font-semibold">{environment.name}</span>
            <p class="text-xs text-neutral"><code>{environment.slug}</code></p>
          </div>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>
    </Layouts.app>
    """
  end
end
