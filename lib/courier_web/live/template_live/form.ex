defmodule CourierWeb.TemplateLive.Form do
  use CourierWeb, :live_view

  alias Courier.Core.{Apps, Templates}
  alias Courier.Core.Templates.Template

  @impl true
  def mount(params, _session, socket) do
    {:ok, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, %{"app_id" => app_id}) do
    template = %Template{app_id: app_id}

    socket
    |> assign(:page_title, "Novo template")
    |> assign(:app, Apps.get_app!(app_id))
    |> assign(:layouts, Templates.list_layouts(app_id))
    |> assign(:template, template)
    |> assign_form(Templates.change_template(template), "{}")
  end

  defp apply_action(socket, :edit, %{"app_id" => app_id, "id" => id}) do
    template = Templates.get_app_template!(app_id, id)

    socket
    |> assign(:page_title, "Editar #{template.code}")
    |> assign(:app, template.app)
    |> assign(:layouts, Templates.list_layouts(app_id))
    |> assign(:template, template)
    |> assign_form(
      Templates.change_template(template),
      Jason.encode!(template.sample_variables, pretty: true)
    )
  end

  defp assign_form(socket, changeset, sample_text) do
    socket
    |> assign(:form, to_form(changeset))
    |> assign(:sample_text, sample_text)
  end

  @impl true
  def handle_event("validate", %{"template" => params}, socket) do
    changeset = Templates.change_template(socket.assigns.template, params)

    {:noreply,
     assign_form(socket, Map.put(changeset, :action, :validate), params["sample_variables"])}
  end

  def handle_event("save", %{"template" => params}, socket) do
    user = socket.assigns.current_scope.user

    result =
      case socket.assigns.live_action do
        :new -> Templates.create_template(socket.assigns.app, params, user)
        :edit -> Templates.update_template(socket.assigns.template, params, user)
      end

    case result do
      {:ok, template} ->
        {:noreply,
         socket
         |> put_flash(:info, "Template salvo.")
         |> push_navigate(to: ~p"/apps/#{socket.assigns.app}/templates/#{template}")}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset, params["sample_variables"])}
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
      app={@app}
    >
      <.back_link navigate={~p"/apps/#{@app}/templates"}>Templates</.back_link>

      <.header>
        {@page_title}
        <:subtitle>
          Liquid: <code>{"{{ variavel }}"}</code>, <code>{"{% for item in lista %}"}</code>, <code>{"{% if flag %}"}</code>, <code>{"{% render 'partial', x: y %}"}</code>. Filtros extras: <code>brl</code>, <code>data_br</code>, <code>data_extenso</code>, <code>plural</code>; com valor vazio,
          <code>brl</code>
          e as datas mostram "-".
        </:subtitle>
      </.header>

      <.card class="p-4">
        <.form
          for={@form}
          id="template_form"
          phx-change="validate"
          phx-submit="save"
          class="grid gap-x-4 sm:grid-cols-2 xl:grid-cols-3"
        >
          <.input field={@form[:code]} label="Código" placeholder="Ex.: pendency_digest" required />
          <.input
            field={@form[:kind]}
            type="select"
            label="Tipo"
            options={[{"Mensagem", "message"}, {"Layout", "layout"}, {"Partial", "partial"}]}
          />
          <.input
            :if={message?(@form)}
            field={@form[:layout_id]}
            type="select"
            label="Layout"
            prompt="Sem layout"
            options={Enum.map(@layouts, &{&1.code, &1.id})}
          />
          <.input field={@form[:description]} label="Descrição" />
          <div :if={message?(@form)} class="col-span-full">
            <.input field={@form[:subject]} label="Assunto" required />
          </div>
          <div class="col-span-full">
            <.input
              field={@form[:html]}
              type="textarea"
              label="HTML"
              rows="16"
              class="w-full textarea font-mono text-xs"
            />
          </div>
          <div class="col-span-full">
            <.input
              field={@form[:text]}
              type="textarea"
              label="Texto"
              rows="10"
              class="w-full textarea font-mono text-xs"
            />
          </div>
          <div :if={message?(@form)} class="col-span-full">
            <.input
              field={@form[:sample_variables]}
              type="textarea"
              label="Variáveis de exemplo (JSON)"
              value={@sample_text}
              rows="10"
              class="w-full textarea font-mono text-xs"
            />
          </div>
          <.acoes class="col-span-full mt-2">
            <.button navigate={cancel_path(@app, @template)}>
              Cancelar
            </.button>
            <.button variant="primary" phx-disable-with="Salvando...">Salvar</.button>
          </.acoes>
        </.form>
      </.card>
    </Layouts.app>
    """
  end

  defp cancel_path(app, %Template{id: nil}), do: ~p"/apps/#{app}/templates"
  defp cancel_path(app, template), do: ~p"/apps/#{app}/templates/#{template}"

  defp message?(form), do: Ecto.Changeset.get_field(form.source, :kind) == :message
end
