defmodule CourierWeb.TemplateLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.Templates
  alias CourierWeb.Format
  alias CourierWeb.TemplateLive.Index

  @impl true
  def mount(%{"app_id" => app_id, "id" => id}, _session, socket) do
    template = Templates.get_app_template!(app_id, id)
    sample = Jason.encode!(template.sample_variables, pretty: true)

    {:ok,
     socket
     |> assign(:page_title, template.code)
     |> assign(:template, template)
     |> assign(:sample, sample)
     |> assign(:preview, preview(template, nil))
     |> assign(:view, :html)
     |> assign(:width, :desktop)
     |> assign(:editing, false)
     |> assign(:variables, sample)
     |> assign(:variables_error, nil)}
  end

  @impl true
  def handle_params(params, _uri, socket),
    do: {:noreply, assign(socket, :tab, tab(params["aba"]))}

  defp tab("visualizacao"), do: :preview
  defp tab(_), do: :data

  defp preview(%{kind: :message} = template, variables),
    do: Templates.preview(template, variables)

  defp preview(_template, _variables), do: nil

  @impl true
  def handle_event("view", %{"view" => view}, socket) when view in ["html", "text"],
    do: {:noreply, assign(socket, :view, String.to_existing_atom(view))}

  def handle_event("width", %{"width" => width}, socket) when width in ["desktop", "mobile"],
    do: {:noreply, assign(socket, :width, String.to_existing_atom(width))}

  def handle_event("toggle_variables", _params, socket),
    do: {:noreply, assign(socket, :editing, not socket.assigns.editing)}

  def handle_event("variables", %{"variables" => text}, socket) do
    socket = assign(socket, :variables, text)

    case Jason.decode(text) do
      {:ok, %{} = variables} ->
        {:noreply,
         socket
         |> assign(:variables_error, nil)
         |> assign(:preview, preview(socket.assigns.template, variables))}

      _ ->
        {:noreply, assign(socket, :variables_error, "JSON inválido: use um objeto.")}
    end
  end

  def handle_event("reset_variables", _params, socket) do
    {:noreply,
     socket
     |> assign(:variables, socket.assigns.sample)
     |> assign(:variables_error, nil)
     |> assign(:preview, preview(socket.assigns.template, nil))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:apps}
      apps={@nav_apps}
      app={@template.app}
    >
      <.back_link navigate={~p"/apps/#{@template.app}/templates"}>Templates</.back_link>

      <.header>
        <code>{@template.code}</code>
        <:subtitle>
          <span class="flex flex-wrap items-center gap-2">
            {@template.app.name}
            <.pilula estado={Index.kind_estado(@template.kind)}>
              {Index.kind_label(@template.kind)}
            </.pilula>
          </span>
        </:subtitle>
        <:novo>
          <.button navigate={~p"/apps/#{@template.app}/templates/#{@template}/edit"}>Editar</.button>
        </:novo>
      </.header>

      <.abas label="Seções do template">
        <:item
          id="tab-data"
          patch={~p"/apps/#{@template.app}/templates/#{@template}"}
          active={@tab == :data}
        >
          Dados
        </:item>
        <:item
          id="tab-preview"
          patch={~p"/apps/#{@template.app}/templates/#{@template}?aba=visualizacao"}
          active={@tab == :preview}
        >
          {if @template.kind == :message, do: "Visualização", else: "Código"}
        </:item>
      </.abas>

      <div :if={@tab == :data} class="grid items-start gap-4 lg:grid-cols-3">
        <.card_section title="Template" class="min-w-0 lg:col-span-2">
          <dl class="grid gap-x-4 gap-y-2 text-sm sm:grid-cols-[150px_minmax(0,1fr)]">
            <dt class="font-semibold text-neutral">Código</dt>
            <dd><code>{@template.code}</code></dd>
            <%= if @template.description do %>
              <dt class="font-semibold text-neutral">Descrição</dt>
              <dd>{@template.description}</dd>
            <% end %>
            <%= if @template.kind == :message do %>
              <dt class="font-semibold text-neutral">Layout</dt>
              <dd>{(@template.layout && @template.layout.code) || "-"}</dd>
              <dt class="font-semibold text-neutral">Assunto</dt>
              <dd><code class="break-all text-xs">{@template.subject}</code></dd>
            <% end %>
            <dt class="font-semibold text-neutral">Versão</dt>
            <dd class="tabular">{@template.version}</dd>
            <dt class="font-semibold text-neutral">Atualizado</dt>
            <dd class="tabular">{Format.datetime(@template.updated_at)}</dd>
          </dl>
        </.card_section>

        <.card id="versions" class="min-w-0">
          <h2 class="px-4 pt-4 pb-2 text-base font-semibold">Versões</h2>
          <div
            :for={version <- @template.versions}
            id={"version-#{version.version}"}
            class="flex flex-col gap-0.5 border-t border-base-300 px-4 py-2.5 text-sm"
          >
            <span class="flex items-center gap-2">
              <span class="tabular font-semibold">v{version.version}</span>
              <.pilula :if={version.version == @template.version} estado={:info}>ativa</.pilula>
            </span>
            <span class="tabular text-xs text-neutral">{Format.datetime(version.inserted_at)}</span>
            <span class="truncate text-xs text-neutral">
              {(version.user && version.user.email) || "-"}
            </span>
          </div>
        </.card>

        <.card_section
          :if={@template.kind == :message}
          title="Variáveis de exemplo"
          class="min-w-0 lg:col-span-3"
        >
          <pre class="overflow-x-auto rounded-box bg-base-200 p-3 text-xs">{@sample}</pre>
          <.link
            patch={~p"/apps/#{@template.app}/templates/#{@template}?aba=visualizacao"}
            class="link mt-3 inline-block text-sm"
          >
            Ver a visualização
          </.link>
        </.card_section>
      </div>

      <.card :if={@tab == :preview} class="flex min-w-0 flex-col" id="template-content">
        <%= if @template.kind == :message do %>
          <div class="flex flex-wrap items-center gap-3 border-b border-base-300 px-4 py-2">
            <div role="tablist" aria-label="Formato do conteúdo" class="tabs tabs-border">
              <button
                :for={{view, label} <- [html: "HTML", text: "Texto"]}
                type="button"
                role="tab"
                aria-selected={to_string(@view == view)}
                phx-click="view"
                phx-value-view={view}
                class={["tab", @view == view && "tab-active"]}
              >
                {label}
              </button>
            </div>
            <p
              :if={match?({:ok, _}, @preview)}
              id="preview-subject"
              class="flex min-w-0 flex-1 basis-64 items-baseline gap-2 text-sm"
            >
              <span class="text-neutral">Assunto</span>
              <span class="truncate font-semibold">{elem(@preview, 1).subject}</span>
            </p>
            <div class="ml-auto flex flex-wrap items-center gap-2">
              <div
                :if={@view == :html}
                role="group"
                aria-label="Largura da prévia"
                class="flex gap-0.5 rounded-field border border-base-300 p-0.5"
              >
                <button
                  :for={{width, label} <- [desktop: "Computador", mobile: "Celular"]}
                  type="button"
                  aria-pressed={to_string(@width == width)}
                  phx-click="width"
                  phx-value-width={width}
                  class={[
                    "h-7 cursor-pointer rounded-selector px-2.5 text-xs font-semibold",
                    if(@width == width,
                      do: "bg-accent/12 font-bold",
                      else: "text-neutral hover:bg-base-200"
                    )
                  ]}
                >
                  {label}
                </button>
              </div>
              <.button
                id="toggle-variables"
                phx-click="toggle_variables"
                aria-pressed={to_string(@editing)}
              >
                {if @editing, do: "Fechar variáveis", else: "Editar variáveis"}
              </.button>
            </div>
          </div>

          <form
            :if={@editing}
            id="variables_form"
            phx-change="variables"
            class="flex flex-col gap-2 border-b border-base-300 px-4 py-3"
          >
            <label for="variables" class="text-sm font-semibold">
              Variáveis desta visualização (não alteram o template)
            </label>
            <textarea
              id="variables"
              name="variables"
              rows="10"
              phx-debounce="400"
              class="textarea w-full font-mono text-xs"
            >{@variables}</textarea>
            <div class="flex flex-wrap items-center justify-between gap-2">
              <p :if={@variables_error} id="variables-error" class="text-sm text-error">
                {@variables_error}
              </p>
              <.button type="button" phx-click="reset_variables" class="ml-auto">
                Voltar às de exemplo
              </.button>
            </div>
          </form>

          <%= case @preview do %>
            <% {:ok, rendered} -> %>
              <div class="bg-base-200 p-4 sm:p-8" id="template-preview">
                <iframe
                  :if={@view == :html and rendered.html_body}
                  sandbox=""
                  title="Visualização do e-mail"
                  srcdoc={rendered.html_body}
                  class={[
                    "mx-auto block h-[max(720px,calc(100vh-18rem))] rounded-box bg-white",
                    if(@width == :mobile, do: "w-[375px]", else: "w-full max-w-[680px]")
                  ]}
                >
                </iframe>
                <pre
                  :if={@view == :text and rendered.text_body}
                  class="mx-auto max-w-[680px] rounded-box bg-base-100 p-4 text-sm whitespace-pre-wrap"
                >{rendered.text_body}</pre>
                <p
                  :if={is_nil(Map.get(rendered, body_key(@view)))}
                  class="text-sm text-neutral"
                >
                  Este template não tem versão em {if @view == :html, do: "HTML", else: "texto"}.
                </p>
              </div>
            <% {:error, {:template_render_error, message}} -> %>
              <div id="preview-error" class="p-4 text-sm text-error">
                A pré-visualização falhou com {if @editing,
                  do: "essas variáveis",
                  else: "as variáveis de exemplo"}: {message}
              </div>
          <% end %>
        <% else %>
          <div class="border-b border-base-300 px-4 py-2">
            <div role="tablist" aria-label="Formato do conteúdo" class="tabs tabs-border">
              <button
                :for={{view, label} <- [html: "HTML", text: "Texto"]}
                type="button"
                role="tab"
                aria-selected={to_string(@view == view)}
                phx-click="view"
                phx-value-view={view}
                class={["tab", @view == view && "tab-active"]}
              >
                {label}
              </button>
            </div>
          </div>
          <div class="bg-base-200 p-4" id="template-source">
            <pre class="rounded-box bg-base-100 p-4 font-mono text-xs whitespace-pre-wrap">{if @view == :html, do: @template.html, else: @template.text}</pre>
          </div>
        <% end %>
      </.card>
    </Layouts.app>
    """
  end

  defp body_key(:html), do: :html_body
  defp body_key(:text), do: :text_body
end
