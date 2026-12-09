defmodule CourierWeb.EnvironmentLive.Show do
  use CourierWeb, :live_view

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig
  alias Courier.Core.Unsubscribes
  alias CourierWeb.Format

  @impl true
  def mount(%{"app_id" => app_id, "id" => id}, _session, socket) do
    environment = Apps.get_environment!(app_id, id)

    {:ok,
     socket
     |> assign(:page_title, "#{environment.app.name} · #{environment.name}")
     |> assign(:environment, environment)
     |> assign_configs()
     |> assign(:unsubscribed_count, Unsubscribes.count(environment))
     |> assign(:unsubscribed, Unsubscribes.list(environment, 10))
     |> assign(:revealed_token, nil)
     |> assign(:revealed_secret, nil)}
  end

  @impl true
  def handle_event("regenerate_token", _params, socket) do
    {:ok, environment, token} = Apps.regenerate_client_token(socket.assigns.environment)

    {:noreply,
     socket
     |> assign(:environment, %{environment | app: socket.assigns.environment.app})
     |> assign(:revealed_token, token)}
  end

  def handle_event("use_provider", %{"provider" => provider}, socket) do
    config = find_config(socket, provider)

    case Apps.activate_email_provider(socket.assigns.environment, config.provider) do
      {:ok, config} ->
        label = ChannelConfig.provider_label(config.provider)

        {:noreply,
         socket
         |> assign_configs()
         |> put_flash(:info, "O ambiente agora envia pelo #{label}.")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Complete a configuração deste provider antes.")}
    end
  end

  def handle_event("register_inbound", %{"provider" => provider}, socket) do
    config = find_config(socket, provider)
    config = Apps.register_webhook(config, inbound_url(socket.assigns.environment, config))
    {:noreply, socket |> assign_configs() |> put_inbound_flash(config)}
  end

  def handle_event("regenerate_inbound", %{"provider" => provider}, socket) do
    config = find_config(socket, provider)

    config =
      Apps.regenerate_inbound_password(config, inbound_url(socket.assigns.environment, config))

    {:noreply, socket |> assign_configs() |> put_inbound_flash(config)}
  end

  def handle_event("regenerate_secret", _params, socket) do
    {:ok, environment, secret} = Apps.regenerate_webhook_secret(socket.assigns.environment)

    {:noreply,
     socket
     |> assign(:environment, %{environment | app: socket.assigns.environment.app})
     |> assign(:revealed_secret, secret)}
  end

  defp put_inbound_flash(socket, config) do
    label = ChannelConfig.provider_label(config.provider)

    if ChannelConfig.webhook_error(config),
      do: put_flash(socket, :warning, "O webhook não foi cadastrado no #{label}."),
      else: put_flash(socket, :info, "Webhook cadastrado no #{label}.")
  end

  defp assign_configs(socket),
    do: assign(socket, :configs, Apps.list_email_configs(socket.assigns.environment))

  defp find_config(socket, provider),
    do: Enum.find(socket.assigns.configs, &(Atom.to_string(&1.provider) == provider))

  defp next_provider(configs), do: List.first(unconfigured(configs))

  defp unconfigured(configs), do: ChannelConfig.providers() -- Enum.map(configs, & &1.provider)

  defp email_path(environment, provider),
    do: ~p"/apps/#{environment.app}/environments/#{environment}/email?#{[provider: provider]}"

  defp inbound_url(environment, %ChannelConfig{provider: :brevo}),
    do: url(~p"/webhooks/brevo/#{environment}")

  defp inbound_url(environment, _config), do: url(~p"/webhooks/postmark/#{environment}")

  defp use_confirm(:sandbox),
    do: "O Courier vai guardar os e-mails sem enviar a ninguém, inclusive os da fila. Continuar?"

  defp use_confirm(provider),
    do:
      "Os próximos e-mails, inclusive os da fila, vão sair pelo #{ChannelConfig.provider_label(provider)}. Continuar?"

  defp webhook_help(:brevo),
    do:
      "O Courier cadastra este webhook transacional no Brevo ao salvar a configuração, com a senha abaixo como token Bearer. Para cadastrar à mão, use a URL e o usuário e a senha abaixo (Basic Auth)."

  defp webhook_help(_provider),
    do:
      "O Courier cadastra este webhook no Postmark ao salvar a configuração. Para cadastrar à mão, use a URL e a credencial abaixo (Basic Auth), com todos os eventos marcados."

  defp token_label(:postmark), do: "Server API Token"
  defp token_label(:brevo), do: "API Key"
  defp token_label(_provider), do: "API Token"

  defp list_summary([]), do: "Vazia"
  defp list_summary(entries), do: Enum.join(entries, ", ")

  defp yes_no(true), do: "Sim"
  defp yes_no(false), do: "Não"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:apps}>
      <.back_link navigate={~p"/apps/#{@environment.app}"}>{@environment.app.name}</.back_link>

      <.header>
        {@environment.name}
        <:subtitle>
          Ambiente <code>{@environment.slug}</code> de {@environment.app.name}
        </:subtitle>
      </.header>

      <.card_section title="Token de envio">
        <:subtitle>
          Vai no header <code>Api-Key</code>. Regenerar invalida o token anterior na hora.
        </:subtitle>

        <div
          :if={@revealed_token}
          id="revealed-token"
          class="space-y-1 rounded-box border border-base-300 border-l-4 border-l-warning p-4"
        >
          <p class="text-sm font-semibold">Copie agora: este token não será mostrado de novo.</p>
          <code class="block text-sm break-all">{@revealed_token}</code>
        </div>

        <div class="flex flex-wrap items-center gap-4">
          <span :if={@environment.client_token_hint} class="text-sm">
            <.pilula estado={:ok}>cl_…{@environment.client_token_hint}</.pilula>
            <span class="ml-2 text-neutral">
              gerado em {Format.datetime(@environment.client_token_generated_at)}
            </span>
          </span>
          <.pilula :if={is_nil(@environment.client_token_hint)} estado={:atencao}>
            Nenhum token gerado
          </.pilula>
          <.button
            id="regenerate-token"
            phx-click="regenerate_token"
            data-confirm={
              @environment.client_token_hint && "O token atual deixa de funcionar agora. Continuar?"
            }
          >
            {if @environment.client_token_hint, do: "Regenerar token", else: "Gerar token"}
          </.button>
        </div>
      </.card_section>

      <.card_section title="E-mail">
        <:subtitle>
          Os e-mails saem pelo provider em uso. A configuração dos outros fica guardada para trocar.
        </:subtitle>

        <div :if={@configs == []}>
          <.pilula estado={:atencao}>Não configurado</.pilula>
        </div>

        <div
          :for={config <- @configs}
          id={"email-config-#{config.provider}"}
          class="space-y-4 rounded-box border border-base-300 p-4"
        >
          <div class="flex flex-wrap items-center gap-3">
            <h3 class="font-bold">{ChannelConfig.provider_label(config.provider)}</h3>
            <.pilula :if={config.active} estado={:ok}>Em uso</.pilula>
          </div>

          <dl class="grid gap-x-6 gap-y-3 text-sm sm:grid-cols-[180px_minmax(0,1fr)]">
            <%= if config.provider != :sandbox do %>
              <dt class="font-semibold text-neutral">{token_label(config.provider)}</dt>
              <dd><code>••••{config.server_token_hint}</code></dd>
            <% end %>
            <dt class="font-semibold text-neutral">Remetente</dt>
            <dd>{config.from_name} &lt;{config.from_email}&gt;</dd>
            <%= if config.provider == :postmark do %>
              <dt class="font-semibold text-neutral">Message stream</dt>
              <dd><code>{config.message_stream}</code></dd>
              <dt class="font-semibold text-neutral">Rastrear aberturas</dt>
              <dd>{yes_no(config.track_opens)}</dd>
              <dt class="font-semibold text-neutral">Rastrear cliques</dt>
              <dd>{yes_no(config.track_links)}</dd>
            <% end %>
          </dl>

          <p :if={config.provider == :sandbox} class="text-sm text-neutral">
            Sandbox: o Courier guarda os e-mails e não envia a ninguém. Veja o conteúdo em <.link
              navigate={~p"/emails?#{[environment_id: @environment.id]}"}
              class="font-semibold texto-marca hover:underline"
            >
              E-mails
            </.link>. Não há eventos de entrega, abertura ou clique.
          </p>
          <p :if={config.provider == :brevo} class="text-sm text-neutral">
            Rastreio de abertura e clique é ligado na conta do Brevo.
          </p>

          <div class="flex flex-wrap gap-2">
            <.button
              :if={!config.active}
              id={"use-#{config.provider}"}
              variant="primary"
              phx-click="use_provider"
              phx-value-provider={config.provider}
              data-confirm={use_confirm(config.provider)}
            >
              Enviar pelo {ChannelConfig.provider_label(config.provider)}
            </.button>
            <.button navigate={email_path(@environment, config.provider)}>
              Editar configuração
            </.button>
          </div>
        </div>

        <div :if={next_provider(@configs)}>
          <.button
            id="configure-provider"
            variant={if @configs == [], do: "primary"}
            navigate={email_path(@environment, next_provider(@configs))}
          >
            {if @configs == [], do: "Configurar e-mail", else: "Configurar outro provider"}
          </.button>
        </div>
      </.card_section>

      <.card_section
        :for={config <- Enum.filter(@configs, &ChannelConfig.receives_events?/1)}
        title={"Webhook do #{ChannelConfig.provider_label(config.provider)}"}
      >
        <:subtitle>{webhook_help(config.provider)}</:subtitle>

        <div
          :if={ChannelConfig.webhook_error(config)}
          id={"inbound-error-#{config.provider}"}
          class="rounded-box border border-base-300 border-l-4 border-l-error p-4 text-sm"
        >
          {ChannelConfig.webhook_error(config)}
        </div>
        <div :if={is_nil(ChannelConfig.webhook_error(config)) && ChannelConfig.webhook_id(config)}>
          <.pilula estado={:ok}>
            Cadastrado no {ChannelConfig.provider_label(config.provider)} (webhook {ChannelConfig.webhook_id(
              config
            )})
          </.pilula>
        </div>

        <dl class="grid gap-x-6 gap-y-3 text-sm sm:grid-cols-[180px_minmax(0,1fr)]">
          <dt class="font-semibold text-neutral">URL</dt>
          <dd><code class="break-all">{inbound_url(@environment, config)}</code></dd>
          <dt class="font-semibold text-neutral">Usuário</dt>
          <dd><code>{Apps.inbound_username()}</code></dd>
          <dt class="font-semibold text-neutral">Senha</dt>
          <dd><code class="break-all">{config.inbound_password}</code></dd>
        </dl>

        <div class="flex flex-wrap gap-2">
          <.button phx-click="register_inbound" phx-value-provider={config.provider}>
            Cadastrar de novo no {ChannelConfig.provider_label(config.provider)}
          </.button>
          <.button
            phx-click="regenerate_inbound"
            phx-value-provider={config.provider}
            data-confirm={"A senha atual deixa de valer. O Courier recadastra o webhook no #{ChannelConfig.provider_label(config.provider)}. Continuar?"}
          >
            Gerar nova senha
          </.button>
        </div>
      </.card_section>

      <.card_section title="Destinatários permitidos e bloqueados">
        <:subtitle>
          Com a lista de permitidos preenchida, só ela recebe. Os bloqueados nunca recebem.
        </:subtitle>

        <dl
          id="recipient-lists"
          class="grid gap-x-6 gap-y-3 text-sm sm:grid-cols-[180px_minmax(0,1fr)]"
        >
          <dt class="font-semibold text-neutral">Permitidos</dt>
          <dd>{list_summary(@environment.allowed_recipients)}</dd>
          <dt class="font-semibold text-neutral">Bloqueados</dt>
          <dd>{list_summary(@environment.blocked_recipients)}</dd>
        </dl>

        <div>
          <.button navigate={~p"/apps/#{@environment.app}/environments/#{@environment}/recipients"}>
            Editar listas
          </.button>
        </div>
      </.card_section>

      <.card_section title="Descadastros de marketing">
        <:subtitle>
          Quem cancelou a inscrição pelo link dos e-mails de marketing. Marketing para estes endereços é
          recusado com <code>recipient_unsubscribed</code>; transacional continua chegando.
        </:subtitle>

        <p :if={@unsubscribed_count == 0} class="text-sm text-neutral">
          Ninguém cancelou a inscrição.
        </p>

        <div :if={@unsubscribed_count > 0} id="unsubscribed" class="space-y-2 text-sm">
          <p class="text-neutral">
            {Format.number(@unsubscribed_count)} {if @unsubscribed_count == 1,
              do: "endereço",
              else: "endereços"}, os mais recentes:
          </p>
          <ul class="divide-y divide-base-300">
            <li :for={s <- @unsubscribed} class="flex justify-between gap-4 py-1.5">
              <span class="truncate">{s.address}</span>
              <span class="tabular text-xs whitespace-nowrap text-neutral">
                {Format.datetime(s.inserted_at)}
              </span>
            </li>
          </ul>
        </div>
      </.card_section>

      <.card_section title="Webhook para a aplicação">
        <:subtitle>
          O Courier avisa cada evento por POST na URL, assinado no header <code>Courier-Signature</code>.
        </:subtitle>

        <div
          :if={@revealed_secret}
          id="revealed-secret"
          class="space-y-1 rounded-box border border-base-300 border-l-4 border-l-warning p-4"
        >
          <p class="text-sm font-semibold">
            Segredo de assinatura. Copie agora: ele não será mostrado de novo.
          </p>
          <code class="block text-sm break-all">{@revealed_secret}</code>
        </div>

        <dl class="grid gap-x-6 gap-y-3 text-sm sm:grid-cols-[180px_minmax(0,1fr)]">
          <dt class="font-semibold text-neutral">URL</dt>
          <dd>
            <code :if={@environment.webhook_url} class="break-all">{@environment.webhook_url}</code>
            <span :if={is_nil(@environment.webhook_url)} class="text-neutral">Não configurado</span>
          </dd>
          <dt :if={@environment.webhook_url} class="font-semibold text-neutral">Eventos</dt>
          <dd :if={@environment.webhook_url}>
            <span :if={@environment.webhook_events == []} class="texto-atencao">
              Nenhum marcado: nada é enviado.
            </span>
            <span :if={@environment.webhook_events != []}>
              {Enum.map_join(@environment.webhook_events, ", ", &Format.event_type/1)}
            </span>
          </dd>
        </dl>

        <div class="flex flex-wrap gap-2">
          <.button navigate={~p"/apps/#{@environment.app}/environments/#{@environment}/webhook"}>
            {if @environment.webhook_url, do: "Editar URL", else: "Configurar webhook"}
          </.button>
          <.button
            :if={@environment.webhook_secret}
            phx-click="regenerate_secret"
            data-confirm="O segredo atual deixa de valer agora. Continuar?"
          >
            Gerar novo segredo
          </.button>
        </div>
      </.card_section>

      <.acoes>
        <.button navigate={~p"/emails?#{[environment_id: @environment.id]}"}>Ver e-mails</.button>
        <.button navigate={~p"/apps/#{@environment.app}/environments/#{@environment}/edit"}>
          Editar
        </.button>
      </.acoes>
    </Layouts.app>
    """
  end
end
