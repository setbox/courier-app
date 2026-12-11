defmodule CourierWeb.TemplateLive.Index do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents

  alias Courier.Core.{Apps, Templates}

  @impl true
  def mount(%{"app_id" => app_id}, _session, socket) do
    app = Apps.get_app!(app_id)

    {:ok,
     socket
     |> assign(:page_title, "Templates · #{app.name}")
     |> assign(:app, app)
     |> assign(:templates, Templates.list_templates(app_id: app.id))}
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
      <.app_header app={@app} aba={:templates}>
        <:novo>
          <.button variant="primary" navigate={~p"/apps/#{@app}/templates/new"}>
            Novo template
          </.button>
        </:novo>
      </.app_header>

      <.empty_state :if={@templates == []} icon="ti-template" title="Nenhum template ainda.">
        Comece pelo layout e pelos partials da aplicação; depois crie as mensagens.
      </.empty_state>

      <.card :if={@templates != []} id="templates">
        <.link
          :for={template <- @templates}
          id={"template-#{template.id}"}
          navigate={~p"/apps/#{@app}/templates/#{template}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-0.5">
            <code class="text-sm font-semibold">{template.code}</code>
            <p :if={template.description} class="truncate text-xs text-neutral">
              {template.description}
            </p>
          </div>
          <.pilula estado={kind_estado(template.kind)}>{kind_label(template.kind)}</.pilula>
          <span class="tabular text-sm text-neutral">v{template.version}</span>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>
    </Layouts.app>
    """
  end

  def kind_label(:message), do: "mensagem"
  def kind_label(:layout), do: "layout"
  def kind_label(:partial), do: "partial"

  def kind_estado(:message), do: :ok
  def kind_estado(_kind), do: :neutro
end
