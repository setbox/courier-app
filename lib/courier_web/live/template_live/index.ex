defmodule CourierWeb.TemplateLive.Index do
  use CourierWeb, :live_view

  alias Courier.Core.{Apps, Templates}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Templates")
     |> assign(:apps, Apps.list_apps())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Map.take(params, ["app_id"])

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: "filters"))
     |> assign(:templates, Templates.list_templates(app_id: filters["app_id"]))}
  end

  @impl true
  def handle_event("filter", %{"filters" => filters}, socket) do
    query = filters |> Map.take(["app_id"]) |> Enum.reject(fn {_k, v} -> v == "" end)
    {:noreply, push_patch(socket, to: ~p"/templates?#{query}")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:templates}>
      <.header>
        Templates
        <:subtitle>
          Mensagens, layouts e partials em Liquid. A aplicação envia o código e as variáveis.
        </:subtitle>
        <:novo>
          <.button
            variant="primary"
            navigate={~p"/templates/new?#{Map.take(@filters, ["app_id"])}"}
          >
            Novo template
          </.button>
        </:novo>
      </.header>

      <.card class="p-4">
        <.form
          for={@filter_form}
          id="filter_form"
          phx-change="filter"
          phx-submit="filter"
          class="grid gap-x-4 sm:grid-cols-3"
        >
          <.input
            field={@filter_form[:app_id]}
            type="select"
            label="Aplicação"
            options={[{"Todas", ""} | Enum.map(@apps, &{&1.name, &1.id})]}
          />
        </.form>
      </.card>

      <.empty_state :if={@templates == []} icon="ti-template" title="Nenhum template ainda.">
        Comece pelo layout e pelos partials da aplicação; depois crie as mensagens.
      </.empty_state>

      <.card :if={@templates != []} id="templates">
        <.link
          :for={template <- @templates}
          id={"template-#{template.id}"}
          navigate={~p"/templates/#{template}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_320px] space-y-0.5">
            <code class="text-sm font-semibold">{template.code}</code>
            <p class="truncate text-xs text-neutral">
              {template.app.name}{if template.description, do: " · #{template.description}"}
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
