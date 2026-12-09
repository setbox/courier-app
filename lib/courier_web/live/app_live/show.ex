defmodule CourierWeb.AppLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.Apps

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    app = Apps.get_app!(id)

    {:ok,
     socket
     |> assign(:page_title, app.name)
     |> assign(:app, app)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:apps}>
      <.back_link navigate={~p"/apps"}>Aplicações</.back_link>

      <.header>
        {@app.name}
        <:subtitle>Identificador <code>{@app.slug}</code></:subtitle>
        <:novo>
          <.button variant="primary" navigate={~p"/apps/#{@app}/environments/new"}>
            Novo ambiente
          </.button>
        </:novo>
      </.header>

      <.empty_state :if={@app.environments == []} icon="ti-stack-2" title="Nenhum ambiente ainda.">
        Cada ambiente tem o seu token, a sua configuração de e-mail e o seu webhook.
      </.empty_state>

      <.card :if={@app.environments != []} id="environments">
        <.link
          :for={env <- @app.environments}
          id={"environment-#{env.id}"}
          navigate={~p"/apps/#{@app}/environments/#{env}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_240px] space-y-0.5">
            <span class="text-sm font-semibold">{env.name}</span>
            <p class="text-xs text-neutral"><code>{env.slug}</code></p>
          </div>
          <.pilula :if={env.client_token_hint} estado={:ok}>cl_…{env.client_token_hint}</.pilula>
          <.pilula :if={is_nil(env.client_token_hint)} estado={:atencao}>sem token</.pilula>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>

      <.acoes>
        <.button navigate={~p"/apps/#{@app}/edit"}>Editar</.button>
      </.acoes>
    </Layouts.app>
    """
  end
end
