defmodule CourierWeb.ProviderLive.Index do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  @impl true
  def mount(%{"app_id" => app_id}, _session, socket) do
    app = Apps.get_app!(app_id)

    {:ok,
     socket
     |> assign(:page_title, "Providers · #{app.name}")
     |> assign(:app, app)
     |> assign(:providers, ChannelConfig.providers())
     |> assign(:counts, Apps.count_environments_by_provider(app))}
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
      <.app_header app={@app} aba={:providers} />

      <.card id="providers">
        <.link
          :for={provider <- @providers}
          id={"provider-#{provider}"}
          navigate={~p"/apps/#{@app}/providers/#{provider}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-0.5">
            <span class="text-sm font-semibold">{ChannelConfig.provider_label(provider)}</span>
            <p class="text-xs text-neutral">{ChannelConfig.provider_description(provider)}</p>
          </div>
          <span class="text-sm text-neutral">{environment_count(@counts[provider])}</span>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>
    </Layouts.app>
    """
  end

  defp environment_count(nil), do: "nenhum ambiente"
  defp environment_count(1), do: "1 ambiente"
  defp environment_count(count), do: "#{count} ambientes"
end
