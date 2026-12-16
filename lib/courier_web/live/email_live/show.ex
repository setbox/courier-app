defmodule CourierWeb.EmailLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.{Emails, Webhooks}
  alias CourierWeb.Format

  @impl true
  def mount(%{"app_id" => app_id, "id" => id}, _session, socket) do
    email = Emails.get_app_email!(app_id, id)

    {:ok,
     socket
     |> assign(:page_title, email.subject)
     |> assign(:email, email)
     |> assign(:deliveries, Webhooks.list_deliveries(email))
     |> assign(:view, :html)
     |> assign(:width, :desktop)
     |> assign(:body, if(connected?(socket), do: load_body(email)))}
  end

  @impl true
  def handle_params(params, _uri, socket),
    do: {:noreply, assign(socket, :tab, tab(params["aba"]))}

  defp tab("visualizacao"), do: :preview
  defp tab(_), do: :data

  defp back_path(%{deleted_at: nil, app: app} = environment),
    do: ~p"/apps/#{app}/environments/#{environment}/emails"

  defp back_path(environment), do: ~p"/apps/#{environment.app}/environments"

  defp back_label(%{deleted_at: nil, name: name}), do: "E-mails de #{name}"
  defp back_label(environment), do: environment.app.name

  defp recipient_status(email, recipient),
    do: if(Emails.sandbox?(email), do: :delivered, else: recipient.status)

  defp load_body(email) do
    case Emails.fetch_body(email) do
      {:ok, body} -> body
      {:error, _} -> :unavailable
    end
  end

  @impl true
  def handle_event("view", %{"view" => view}, socket) when view in ["html", "text"],
    do: {:noreply, assign(socket, :view, String.to_existing_atom(view))}

  def handle_event("width", %{"width" => width}, socket) when width in ["desktop", "mobile"],
    do: {:noreply, assign(socket, :width, String.to_existing_atom(width))}

  def handle_event("redeliver", %{"id" => id}, socket) do
    {:ok, _} = id |> Webhooks.get_delivery!() |> Webhooks.redeliver()

    {:noreply,
     socket
     |> assign(:deliveries, Webhooks.list_deliveries(socket.assigns.email))
     |> put_flash(:info, "Reenvio agendado.")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:apps}
      apps={@nav_apps}
      app={@email.environment.app}
    >
      <.back_link navigate={back_path(@email.environment)}>
        {back_label(@email.environment)}
      </.back_link>

      <.header>
        {@email.subject}
        <:subtitle>
          <span class="flex flex-wrap items-center gap-2">
            {@email.environment.app.name} / {@email.environment.name}
            <.pilula estado={Format.estado(Emails.situation(@email))}>
              {Format.email_situation(Emails.situation(@email))}
            </.pilula>
          </span>
        </:subtitle>
      </.header>

      <div
        :if={Emails.sandbox?(@email)}
        id="sandbox-notice"
        class="rounded-box border border-base-300 border-l-4 border-l-warning p-4 text-sm"
      >
        Este e-mail foi entregue ao Sandbox do Courier, que o guardou. Não saiu por um provider real.
      </div>

      <.abas label="Seções do e-mail">
        <:item
          id="tab-data"
          patch={~p"/apps/#{@email.environment.app}/emails/#{@email}"}
          active={@tab == :data}
        >
          Dados
        </:item>
        <:item
          id="tab-preview"
          patch={~p"/apps/#{@email.environment.app}/emails/#{@email}?aba=visualizacao"}
          active={@tab == :preview}
        >
          Visualização
        </:item>
      </.abas>

      <div :if={@tab == :data} class="grid items-start gap-4 lg:grid-cols-2">
        <.card_section title="Envio" class="min-w-0 lg:col-span-2">
          <dl class="grid gap-x-4 gap-y-2 text-sm sm:grid-cols-[150px_minmax(0,1fr)]">
            <dt class="font-semibold text-neutral">Id</dt>
            <dd class="break-all"><code>{@email.id}</code></dd>
            <dt class="font-semibold text-neutral">Remetente</dt>
            <dd>{@email.from}</dd>
            <%= if @email.reply_to do %>
              <dt class="font-semibold text-neutral">Responder para</dt>
              <dd>{@email.reply_to}</dd>
            <% end %>
            <%= if @email.template do %>
              <dt class="font-semibold text-neutral">Template</dt>
              <dd>
                <.link
                  navigate={~p"/apps/#{@email.environment.app}/templates/#{@email.template}"}
                  class="link"
                >
                  <code>{@email.template.code}</code>
                </.link>
                <span class="tabular text-neutral">v{@email.template_version}</span>
              </dd>
            <% end %>
            <dt class="font-semibold text-neutral">Categoria</dt>
            <dd>{Format.category(@email.category)}</dd>
            <%= if @email.provider do %>
              <dt class="font-semibold text-neutral">Provider</dt>
              <dd>{Courier.Core.Apps.ChannelConfig.provider_label(@email.provider)}</dd>
            <% end %>
            <dt class="font-semibold text-neutral">Recebido</dt>
            <dd class="tabular">{Format.datetime(@email.inserted_at)}</dd>
            <dt class="font-semibold text-neutral">Enviado</dt>
            <dd class="tabular">{Format.datetime(@email.sent_at)}</dd>
            <%= if @email.failed_at do %>
              <dt class="font-semibold text-neutral">Falhou em</dt>
              <dd class="tabular">{Format.datetime(@email.failed_at)}</dd>
            <% end %>
            <%= if @email.error_message do %>
              <dt class="font-semibold text-neutral">Erro</dt>
              <dd class="text-error">
                {if @email.error_code, do: "#{@email.error_code}: "}{@email.error_message}
              </dd>
            <% end %>
            <dt class="font-semibold text-neutral">Tentativas</dt>
            <dd class="tabular">{@email.attempts}</dd>
            <%= if @email.provider_message_id do %>
              <dt class="font-semibold text-neutral">MessageID do provider</dt>
              <dd class="break-all"><code>{@email.provider_message_id}</code></dd>
            <% end %>
            <%= if @email.idempotency_key do %>
              <dt class="font-semibold text-neutral">Idempotency-Key</dt>
              <dd class="break-all"><code>{@email.idempotency_key}</code></dd>
            <% end %>
            <%= if @email.tag do %>
              <dt class="font-semibold text-neutral">Tag</dt>
              <dd>{@email.tag}</dd>
            <% end %>
            <%= if @email.metadata != %{} do %>
              <dt class="font-semibold text-neutral">Metadata</dt>
              <dd><code class="break-all">{Jason.encode!(@email.metadata)}</code></dd>
            <% end %>
          </dl>
        </.card_section>

        <.card id="recipients" class="min-w-0">
          <h2 class="px-4 pt-4 pb-2 text-base font-semibold">Destinatários</h2>
          <div
            :for={r <- @email.recipients}
            class="flex flex-wrap items-center gap-x-3 gap-y-1 border-t border-base-300 px-4 py-2.5"
          >
            <span class="flex min-w-0 flex-1 flex-col">
              <span class="truncate text-sm font-semibold">{r.address}</span>
              <span class="flex flex-wrap gap-x-1 text-xs text-neutral">
                <span>{Format.recipient_kind(r.kind)}</span>
                <span :if={r.opened_at}>
                  · aberto em <span class="tabular">{Format.datetime(r.opened_at)}</span>
                </span>
                <span :if={r.clicked_at}>
                  · clicado em <span class="tabular">{Format.datetime(r.clicked_at)}</span>
                </span>
              </span>
              <span :if={r.detail} class="text-xs text-neutral">{r.detail}</span>
            </span>
            <.pilula estado={Format.estado(recipient_status(@email, r))}>
              {Format.recipient_status(recipient_status(@email, r))}
            </.pilula>
          </div>
        </.card>

        <.card_section title="Eventos" class="min-w-0">
          <ol id="events" class="space-y-2">
            <li :for={ev <- @email.events} class="flex items-baseline gap-x-3 text-sm">
              <span class="tabular w-36 shrink-0 text-xs text-neutral">
                {Format.datetime(ev.occurred_at)}
              </span>
              <span class="flex min-w-0 flex-col">
                <span class="font-semibold">{Format.event_type(ev.type)}</span>
                <span
                  :if={ev.recipient && length(@email.recipients) > 1}
                  class="truncate text-xs text-neutral"
                >
                  {ev.recipient.address}
                </span>
              </span>
            </li>
          </ol>
        </.card_section>

        <.card_section title="Webhooks para a aplicação" class="min-w-0 lg:col-span-2">
          <p :if={@deliveries == []} class="text-sm text-neutral">Nenhum webhook enviado.</p>
          <div :if={@deliveries != []} class="overflow-x-auto">
            <.table id="deliveries" rows={@deliveries}>
              <:col :let={d} label="Evento">{Format.event_type(d.email_event.type)}</:col>
              <:col :let={d} label="Status">
                <.pilula estado={Format.estado(d.status)}>
                  {Format.delivery_status(d.status)}
                </.pilula>
              </:col>
              <:col :let={d} label="Tentativas" numeric>{d.attempts}</:col>
              <:col :let={d} label="Resposta">{d.response_status || d.response_error || "-"}</:col>
              <:action :let={d}>
                <.button phx-click="redeliver" phx-value-id={d.id}>Reenviar</.button>
              </:action>
            </.table>
          </div>
        </.card_section>
      </div>

      <.card :if={@tab == :preview} class="flex min-w-0 flex-col" id="email-content">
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
        </div>
        <dl class="grid grid-cols-[64px_minmax(0,1fr)] gap-x-2 gap-y-0.5 border-b border-base-300 px-4 py-2 text-xs">
          <dt class="text-neutral">De</dt>
          <dd class="truncate">{@email.from}</dd>
          <dt class="text-neutral">Para</dt>
          <dd class="truncate">{Enum.map_join(@email.recipients, ", ", & &1.address)}</dd>
          <dt class="text-neutral">Assunto</dt>
          <dd class="truncate font-semibold">{@email.subject}</dd>
        </dl>
        <div class="bg-base-200 p-4 sm:p-8" id="email-body">
          <p :if={is_nil(@body)} class="text-sm text-neutral">Carregando o conteúdo...</p>
          <p :if={@body == :unavailable} class="text-sm text-error">
            O conteúdo não está disponível no armazenamento.
          </p>
          <%= if is_map(@body) do %>
            <iframe
              :if={@view == :html and @body.html_body}
              sandbox=""
              title="Visualização do e-mail"
              srcdoc={@body.html_body}
              class={[
                "mx-auto block h-[max(720px,calc(100vh-18rem))] rounded-box bg-white",
                if(@width == :mobile, do: "w-[375px]", else: "w-full max-w-[680px]")
              ]}
            >
            </iframe>
            <p :if={@view == :html and is_nil(@body.html_body)} class="text-sm text-neutral">
              Este e-mail não tem versão em HTML.
            </p>
            <pre
              :if={@view == :text and @body.text_body}
              class="mx-auto max-w-[680px] rounded-box bg-base-100 p-4 text-sm whitespace-pre-wrap"
            >{@body.text_body}</pre>
            <p :if={@view == :text and is_nil(@body.text_body)} class="text-sm text-neutral">
              Este e-mail não tem versão em texto.
            </p>
          <% end %>
        </div>
      </.card>
    </Layouts.app>
    """
  end
end
