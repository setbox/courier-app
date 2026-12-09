defmodule CourierWeb.TemplateLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.Templates
  alias CourierWeb.Format
  alias CourierWeb.TemplateLive.Index

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    template = Templates.get_template!(id)

    {:ok,
     socket
     |> assign(:page_title, template.code)
     |> assign(:template, template)
     |> assign(:preview, preview(template))
     |> assign(:view, :html)
     |> assign(:width, :desktop)}
  end

  defp preview(%{kind: :message} = template), do: Templates.preview(template)
  defp preview(_template), do: nil

  @impl true
  def handle_event("view", %{"view" => view}, socket) when view in ["html", "text"],
    do: {:noreply, assign(socket, :view, String.to_existing_atom(view))}

  def handle_event("width", %{"width" => width}, socket) when width in ["desktop", "mobile"],
    do: {:noreply, assign(socket, :width, String.to_existing_atom(width))}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:templates}>
      <.back_link navigate={~p"/templates?#{%{app_id: @template.app_id}}"}>Templates</.back_link>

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
      </.header>

      <div class="grid items-start gap-4 lg:grid-cols-2">
        <div class="flex min-w-0 flex-col gap-4">
          <.card_section title="Template">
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

          <.card_section :if={@template.kind == :message} title="Variáveis de exemplo">
            <pre class="overflow-x-auto rounded-box bg-base-200 p-3 text-xs">{Jason.encode!(@template.sample_variables, pretty: true)}</pre>
          </.card_section>

          <.card id="versions">
            <h2 class="px-4 pt-4 pb-2 text-base font-semibold">Versões</h2>
            <div
              :for={version <- @template.versions}
              id={"version-#{version.version}"}
              class="flex flex-wrap items-center gap-x-3 gap-y-1 border-t border-base-300 px-4 py-2.5 text-sm"
            >
              <span class="tabular w-10 font-semibold">v{version.version}</span>
              <span class="tabular text-neutral">{Format.datetime(version.inserted_at)}</span>
              <span class="text-neutral">{(version.user && version.user.email) || "-"}</span>
            </div>
          </.card>
        </div>

        <.card class="flex min-w-0 flex-col lg:sticky lg:top-16" id="template-content">
          <div class="flex flex-wrap items-center justify-between gap-2 border-b border-base-300 px-4 py-2">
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
            <div
              :if={@view == :html and match?({:ok, _}, @preview)}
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
          </div>
          <%= case @preview do %>
            <% {:ok, rendered} -> %>
              <dl class="grid grid-cols-[64px_minmax(0,1fr)] gap-x-2 border-b border-base-300 px-4 py-2 text-xs">
                <dt class="text-neutral">Assunto</dt>
                <dd class="truncate font-semibold">{rendered.subject}</dd>
              </dl>
              <div class="h-[680px] overflow-auto bg-base-200 p-4" id="template-preview">
                <iframe
                  :if={@view == :html and rendered.html_body}
                  sandbox=""
                  srcdoc={rendered.html_body}
                  class={[
                    "mx-auto block h-full rounded-box bg-white",
                    if(@width == :mobile, do: "w-[375px]", else: "w-full max-w-[680px]")
                  ]}
                >
                </iframe>
                <pre
                  :if={@view == :text and rendered.text_body}
                  class="rounded-box bg-base-100 p-4 text-sm whitespace-pre-wrap"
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
                A pré-visualização falhou com as variáveis de exemplo: {message}
              </div>
            <% nil -> %>
              <div class="h-[680px] overflow-auto bg-base-200 p-4" id="template-source">
                <pre class="rounded-box bg-base-100 p-4 font-mono text-xs whitespace-pre-wrap">{if @view == :html, do: @template.html, else: @template.text}</pre>
              </div>
          <% end %>
        </.card>
      </div>

      <.acoes>
        <.button navigate={~p"/templates/#{@template}/edit"}>Editar</.button>
      </.acoes>
    </Layouts.app>
    """
  end

  defp body_key(:html), do: :html_body
  defp body_key(:text), do: :text_body
end
