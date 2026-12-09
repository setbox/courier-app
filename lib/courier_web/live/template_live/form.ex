defmodule CourierWeb.TemplateLive.Form do
  use CourierWeb, :live_view

  alias Courier.Core.{Apps, Templates}
  alias Courier.Core.Templates.Template

  @impl true
  def mount(params, _session, socket) do
    {:ok, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, params) do
    template = %Template{app_id: params["app_id"]}

    socket
    |> assign(:page_title, "Novo template")
    |> assign(:apps, Apps.list_apps())
    |> assign(:template, template)
    |> assign_form(Templates.change_template(template), "{}")
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    template = Templates.get_template!(id)

    socket
    |> assign(:page_title, "Editar #{template.code}")
    |> assign(:apps, [])
    |> assign(:template, template)
    |> assign_form(
      Templates.change_template(template),
      Jason.encode!(template.sample_variables, pretty: true)
    )
  end

  defp assign_form(socket, changeset, sample_text) do
    app_id = Ecto.Changeset.get_field(changeset, :app_id) || socket.assigns.template.app_id

    socket
    |> assign(:form, to_form(changeset))
    |> assign(:sample_text, sample_text)
    |> assign(:layouts, if(app_id, do: Templates.list_layouts(app_id), else: []))
  end

  @impl true
  def handle_event("validate", %{"template" => params}, socket) do
    template = with_app(socket.assigns.template, params)
    changeset = Templates.change_template(template, params)

    {:noreply,
     socket
     |> assign(:template, template)
     |> assign_form(Map.put(changeset, :action, :validate), params["sample_variables"])}
  end

  def handle_event("save", %{"template" => params}, socket) do
    user = socket.assigns.current_scope.user

    result =
      case socket.assigns.live_action do
        :new ->
          case params["app_id"] do
            id when id in [nil, ""] ->
              {:error,
               socket.assigns.template
               |> Templates.change_template(params)
               |> Ecto.Changeset.add_error(:app_id, "escolha a aplicação")}

            id ->
              Templates.create_template(Apps.get_app!(id), params, user)
          end

        :edit ->
          Templates.update_template(socket.assigns.template, Map.delete(params, "app_id"), user)
      end

    case result do
      {:ok, template} ->
        {:noreply,
         socket
         |> put_flash(:info, "Template salvo.")
         |> push_navigate(to: ~p"/templates/#{template}")}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset, params["sample_variables"])}
    end
  end

  defp with_app(%Template{id: nil} = template, %{"app_id" => app_id}),
    do: %{template | app_id: if(app_id == "", do: nil, else: app_id)}

  defp with_app(template, _params), do: template

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:templates}>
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
          <.input
            :if={@live_action == :new}
            field={@form[:app_id]}
            type="select"
            label="Aplicação"
            prompt="Escolha"
            options={Enum.map(@apps, &{&1.name, &1.id})}
            required
          />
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
            <.button navigate={if @template.id, do: ~p"/templates/#{@template}", else: ~p"/templates"}>
              Cancelar
            </.button>
            <.button variant="primary" phx-disable-with="Salvando...">Salvar</.button>
          </.acoes>
        </.form>
      </.card>
    </Layouts.app>
    """
  end

  defp message?(form), do: Ecto.Changeset.get_field(form.source, :kind) == :message
end
