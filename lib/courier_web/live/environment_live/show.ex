defmodule CourierWeb.EnvironmentLive.Show do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents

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
  def handle_params(params, _uri, socket),
    do: {:noreply, assign(socket, :tab, tab(params["aba"]))}

  defp tab("configuracoes"), do: :settings
  defp tab("destinatarios"), do: :recipients
  defp tab(_), do: :providers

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

  def handle_event("add_provider", %{"provider" => provider}, socket) do
    case Enum.find(socket.assigns.available, &(Atom.to_string(&1) == provider)) do
      nil ->
        {:noreply, put_flash(socket, :error, "Escolha um provider da lista.")}

      provider ->
        {:noreply, push_navigate(socket, to: email_path(socket.assigns.environment, provider))}
    end
  end

  def handle_event("remove_provider", %{"provider" => provider}, socket) do
    config = find_config(socket, provider)

    case Apps.delete_email_config(socket.assigns.environment, config.provider) do
      {:ok, config} ->
        {:noreply,
         socket
         |> assign_configs()
         |> put_flash(:info, removed_message(config))}

      {:error, :default_provider} ->
        {:noreply,
         put_flash(socket, :error, "Defina outro provider como padrão antes de remover este.")}

      {:error, :not_found} ->
        {:noreply, assign_configs(socket)}
    end
  end

  def handle_event("regenerate_secret", _params, socket) do
    {:ok, environment, secret} = Apps.regenerate_webhook_secret(socket.assigns.environment)

    {:noreply,
     socket
     |> assign(:environment, %{environment | app: socket.assigns.environment.app})
     |> assign(:revealed_secret, secret)}
  end

  def handle_event("delete", _params, socket) do
    app = socket.assigns.environment.app

    configs = Apps.list_email_configs(socket.assigns.environment)

    message =
      case Apps.delete_environment(socket.assigns.environment) do
        {:ok, result} -> deleted_message(result, configs)
        {:error, :not_found} -> "O ambiente já tinha sido excluído."
      end

    {:noreply,
     socket |> put_flash(:info, message) |> push_navigate(to: ~p"/apps/#{app}/environments")}
  end

  defp deleted_message(result, configs) do
    [deleted_text(result), ChannelConfig.webhook_removal_notice(configs, result)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp deleted_text(:removed), do: "Ambiente excluído."

  defp deleted_text(:soft_deleted),
    do: "Ambiente excluído. O histórico e as contagens continuam."

  defp assign_configs(socket) do
    environment = socket.assigns.environment

    socket
    |> assign(:configs, Apps.list_email_configs(environment))
    |> assign(:available, Apps.available_providers(environment))
  end

  defp removed_message(config) do
    [
      "#{ChannelConfig.provider_label(config.provider)} removido do ambiente.",
      ChannelConfig.webhook_removal_notice([config], :removed)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" ")
  end

  defp find_config(socket, provider),
    do: Enum.find(socket.assigns.configs, &(Atom.to_string(&1.provider) == provider))

  defp email_path(environment, provider),
    do: ~p"/apps/#{environment.app}/environments/#{environment}/email?#{[provider: provider]}"

  defp remove_confirm(config) do
    label = ChannelConfig.provider_label(config.provider)

    events =
      if ChannelConfig.receives_events?(config),
        do:
          " Eventos que o #{label} mandar depois, como abertura e clique de e-mails já enviados por ele, deixam de entrar.",
        else: ""

    "A configuração e a credencial do #{label} saem deste ambiente, sem volta. O histórico já gravado continua.#{events} Remover?"
  end

  defp use_confirm(:sandbox),
    do: "O Courier vai guardar os e-mails sem enviar a ninguém, inclusive os da fila. Continuar?"

  defp use_confirm(provider),
    do:
      "Os próximos e-mails, inclusive os da fila, vão sair pelo #{ChannelConfig.provider_label(provider)}. Continuar?"

  defp list_summary([]), do: "Vazia"
  defp list_summary(entries), do: Enum.join(entries, ", ")

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:apps}
      apps={@nav_apps}
      app={@environment.app}
    >
      <.environment_header environment={@environment} aba={@tab} />

      <p :if={@tab == :providers} class="text-sm text-neutral">
        {if @configs == [],
          do: "Adicione um provider para este ambiente poder enviar.",
          else: "Os e-mails saem pelo provider padrão. Os outros ficam guardados para trocar."}
      </p>

      <.card :if={@tab == :providers and @configs != []} id="providers">
        <div
          :for={config <- @configs}
          id={"provider-#{config.provider}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-3 border-t border-base-300 p-4 first:border-t-0"
        >
          <div class="min-w-0 flex-[1_1_280px] space-y-1">
            <div class="flex flex-wrap items-center gap-2">
              <h2 class="font-semibold">{ChannelConfig.provider_label(config.provider)}</h2>
              <.pilula :if={config.active} estado={:ok}>Padrão</.pilula>
              <.pilula :if={ChannelConfig.webhook_error(config)} estado={:erro}>
                Webhook com erro
              </.pilula>
            </div>
            <p class="text-sm break-words text-neutral">
              Remetente: {config.from_name} &lt;{config.from_email}&gt;
            </p>
          </div>
          <div class="flex flex-wrap gap-2">
            <.button
              :if={!config.active}
              id={"use-#{config.provider}"}
              phx-click="use_provider"
              phx-value-provider={config.provider}
              data-confirm={use_confirm(config.provider)}
            >
              Definir como padrão
            </.button>
            <.button
              id={"edit-#{config.provider}"}
              navigate={email_path(@environment, config.provider)}
            >
              Editar
            </.button>
            <.button
              :if={!config.active}
              id={"remove-#{config.provider}"}
              variant="destrutivo"
              phx-click="remove_provider"
              phx-value-provider={config.provider}
              data-confirm={remove_confirm(config)}
            >
              Remover
            </.button>
          </div>
        </div>
      </.card>

      <.card_section
        :if={@tab == :providers and @available != []}
        title="Adicionar provider"
      >
        <:subtitle>Os ativos em Ajustes &gt; Providers que este ambiente ainda não tem.</:subtitle>
        <.form
          for={%{}}
          id="add-provider"
          phx-submit="add_provider"
          class="grid gap-x-4 sm:grid-cols-2 xl:grid-cols-3"
        >
          <.input
            type="select"
            name="provider"
            value=""
            label="Provider"
            prompt="Escolha um provider"
            options={Enum.map(@available, &{ChannelConfig.provider_label(&1), &1})}
            required
          />
          <.acoes class="col-span-full mt-2">
            <.button variant="primary">Adicionar</.button>
          </.acoes>
        </.form>
      </.card_section>

      <.card_section :if={@tab == :settings} title="Token de envio">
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

      <.card_section :if={@tab == :settings} title="Webhook para a aplicação">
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

      <.card_section :if={@tab == :recipients} title="Destinatários permitidos e bloqueados">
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

      <.card_section :if={@tab == :recipients} title="Descadastros de marketing">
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

      <.acoes :if={@tab == :settings}>
        <:destrutiva>
          <.button
            id="delete-environment"
            variant="destrutivo"
            phx-click="delete"
            data-confirm="O token deixa de funcionar agora e o ambiente sai das telas, sem volta. Se já houve envio, o histórico e as contagens continuam. Os e-mails que já estão na fila ainda serão enviados. Excluir?"
          >
            Excluir
          </.button>
        </:destrutiva>
      </.acoes>
    </Layouts.app>
    """
  end
end
