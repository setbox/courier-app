defmodule CourierWeb.AppLive.Show do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  @impl true
  def mount(%{"app_id" => id}, _session, socket) do
    app = Apps.get_app!(id)

    {:ok,
     socket
     |> assign(:page_title, app.name)
     |> assign(:app, app)
     |> assign(:providers, Apps.active_providers(app))}
  end

  defp provider_label(nil), do: "sem provider"
  defp provider_label(provider), do: ChannelConfig.provider_label(provider)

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
      <.app_header app={@app} aba={:environments}>
        <:novo>
          <.button navigate={~p"/apps/#{@app}/edit"}>Editar</.button>
          <.button variant="primary" navigate={~p"/apps/#{@app}/environments/new"}>
            Novo ambiente
          </.button>
        </:novo>
      </.app_header>

      <.empty_state :if={@app.environments == []} icon="ti-stack-2" title="Nenhum ambiente ainda.">
        Cada ambiente tem o seu token, a sua configuração de e-mail e o seu webhook.
      </.empty_state>

      <.card :if={@app.environments != []} id="environments">
        <.link
          :for={env <- @app.environments}
          id={"environment-#{env.id}"}
          navigate={~p"/apps/#{@app}/environments/#{env}/emails"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_240px] space-y-0.5">
            <span class="text-sm font-semibold">{env.name}</span>
            <p class="text-xs text-neutral">
              {provider_label(@providers[env.id])}<span :if={env.slug != env.name}> · <code>{env.slug}</code></span>
            </p>
          </div>
          <.pilula :if={env.client_token_hint} estado={:ok}>cl_…{env.client_token_hint}</.pilula>
          <.pilula :if={is_nil(env.client_token_hint)} estado={:atencao}>sem token</.pilula>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>
    </Layouts.app>
    """
  end
end
