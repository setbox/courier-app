defmodule CourierWeb.EnvironmentLive.EmailConfig do
  use CourierWeb, :live_view

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  @impl true
  def mount(%{"app_id" => app_id, "id" => id} = params, _session, socket) do
    environment = Apps.get_environment!(app_id, id)
    active = Apps.email_config(environment)
    provider = provider(params["provider"]) || (active && active.provider) || :postmark
    config = Apps.email_config_for_edit(environment, provider)

    if config.id || provider in Apps.available_providers(environment) do
      {:ok, assign_config(socket, environment, provider, active, config)}
    else
      {:ok,
       socket
       |> put_flash(:error, inactive_message(provider))
       |> push_navigate(to: ~p"/apps/#{environment.app}/environments/#{environment}")}
    end
  end

  defp assign_config(socket, environment, provider, active, config) do
    socket
    |> assign(:page_title, "#{ChannelConfig.provider_label(provider)} · #{environment.name}")
    |> assign(:provider, provider)
    |> assign(:description, provider_description(provider))
    |> assign(:environment, environment)
    |> assign(:active, active)
    |> assign(:config, config)
    |> assign_form(Apps.change_email_config(config))
  end

  defp provider_description(provider) do
    case Apps.get_provider_by_adapter(provider) do
      nil -> nil
      registered -> registered.description
    end
  end

  defp inactive_message(provider),
    do: "O #{ChannelConfig.provider_label(provider)} está inativo e não pode ser adicionado."

  @impl true
  def handle_event("validate", %{"channel_config" => params}, socket) do
    changeset = Apps.change_email_config(socket.assigns.config, params)
    {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
  end

  def handle_event("save", %{"channel_config" => params}, socket) do
    %{environment: environment, provider: provider} = socket.assigns
    params = Map.put(params, "provider", Atom.to_string(provider))

    case Apps.save_email_config(environment, params, inbound_url(environment, provider)) do
      {:ok, config} ->
        {:noreply,
         socket
         |> put_flash(flash_kind(config), saved_message(config, socket.assigns.active))
         |> push_navigate(to: ~p"/apps/#{environment.app}/environments/#{environment}")}

      {:error, :provider_inactive} ->
        {:noreply, put_flash(socket, :error, inactive_message(provider))}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  def handle_event("register_inbound", _params, socket) do
    %{environment: environment, provider: provider, config: config} = socket.assigns
    config = Apps.register_webhook(config, inbound_url(environment, provider))
    {:noreply, socket |> assign(:config, config) |> put_inbound_flash(config)}
  end

  def handle_event("regenerate_inbound", _params, socket) do
    %{environment: environment, provider: provider, config: config} = socket.assigns
    config = Apps.regenerate_inbound_password(config, inbound_url(environment, provider))
    {:noreply, socket |> assign(:config, config) |> put_inbound_flash(config)}
  end

  defp put_inbound_flash(socket, config) do
    label = ChannelConfig.provider_label(config.provider)

    if ChannelConfig.webhook_error(config),
      do: put_flash(socket, :warning, "O webhook não foi cadastrado no #{label}."),
      else: put_flash(socket, :info, "Webhook cadastrado no #{label}.")
  end

  defp webhook_registered?(config),
    do:
      is_nil(ChannelConfig.webhook_error(config)) and not is_nil(ChannelConfig.webhook_id(config))

  defp provider(value),
    do: Enum.find(ChannelConfig.providers(), &(Atom.to_string(&1) == value))

  defp inbound_url(environment, :brevo), do: url(~p"/webhooks/brevo/#{environment}")
  defp inbound_url(environment, _provider), do: url(~p"/webhooks/postmark/#{environment}")

  defp assign_form(socket, changeset), do: assign(socket, :form, to_form(changeset))

  defp flash_kind(config) do
    if ChannelConfig.webhook_error(config), do: :warning, else: :info
  end

  defp saved_message(%{active: true} = config, _active), do: saved_message(config)

  defp saved_message(config, active) do
    "#{saved_message(config)} O ambiente continua enviando pelo #{ChannelConfig.provider_label(active.provider)}."
  end

  defp saved_message(config) do
    label = ChannelConfig.provider_label(config.provider)

    cond do
      not ChannelConfig.receives_events?(config) ->
        "Configuração salva."

      ChannelConfig.webhook_error(config) ->
        "Configuração salva, mas o webhook não foi cadastrado no #{label}."

      true ->
        "Configuração salva e webhook cadastrado no #{label}."
    end
  end

  defp manual_help(:brevo),
    do: "Crie um webhook transacional com todos os eventos e Basic Auth, usando os dados abaixo."

  defp manual_help(_provider),
    do:
      "Crie um webhook em cada stream (o transacional e o broadcast, de marketing), com todos os eventos e Basic Auth, usando os dados abaixo."

  defp token_label(:postmark), do: "Server API Token"
  defp token_label(:brevo), do: "API Key"
  defp token_label(_provider), do: "API Token"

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
      <.back_link navigate={~p"/apps/#{@environment.app}/environments/#{@environment}"}>
        {@environment.app.name} / {@environment.name}
      </.back_link>

      <.header>
        {ChannelConfig.provider_label(@provider)}
        <:subtitle :if={@description}>{@description}</:subtitle>
      </.header>

      <.card class="p-4">
        <.form
          for={@form}
          id="config_form"
          phx-change="validate"
          phx-submit="save"
          class="grid gap-x-4 sm:grid-cols-2 xl:grid-cols-3"
        >
          <.input
            :if={@provider != :sandbox}
            field={@form[:server_token]}
            type="password"
            label={token_label(@provider)}
            value=""
            autocomplete="new-password"
            placeholder={
              @config.server_token_hint &&
                "••••#{@config.server_token_hint} (deixe vazio para manter)"
            }
          />
          <.input
            :if={@provider == :postmark}
            field={@form[:message_stream]}
            label="Message stream (transacional)"
          />
          <.input field={@form[:from_email]} type="email" label="E-mail do remetente" />
          <.input field={@form[:from_name]} label="Nome do remetente" />
          <.input
            :if={@provider == :postmark}
            field={@form[:track_opens]}
            type="checkbox"
            label="Rastrear aberturas"
          />
          <.input
            :if={@provider == :postmark}
            field={@form[:track_links]}
            type="checkbox"
            label="Rastrear cliques"
          />
          <.acoes class="col-span-full mt-2">
            <.button navigate={~p"/apps/#{@environment.app}/environments/#{@environment}"}>
              Cancelar
            </.button>
            <.button variant="primary" phx-disable-with="Salvando...">Salvar</.button>
          </.acoes>
        </.form>
      </.card>

      <.card_section :if={@config.id && ChannelConfig.receives_events?(@config)} title="Webhook">
        <:subtitle>
          Por ele o {ChannelConfig.provider_label(@provider)} avisa o Courier da entrega. O Courier
          cadastra sozinho ao salvar.
        </:subtitle>

        <div
          :if={ChannelConfig.webhook_error(@config)}
          id="inbound-error"
          class="rounded-box border border-base-300 border-l-4 border-l-error p-4 text-sm"
        >
          {ChannelConfig.webhook_error(@config)}
        </div>

        <div class="flex flex-wrap items-center gap-4">
          <.pilula
            :if={webhook_registered?(@config)}
            estado={:ok}
          >
            Cadastrado no {ChannelConfig.provider_label(@provider)}
          </.pilula>
          <.button
            :if={not webhook_registered?(@config)}
            id="register-inbound"
            phx-click="register_inbound"
          >
            Tentar de novo
          </.button>
        </div>

        <details id="inbound-manual" class="text-sm">
          <summary class="cursor-pointer font-semibold">Cadastrar à mão</summary>
          <p class="mt-3 text-neutral">{manual_help(@provider)}</p>
          <dl class="mt-3 mb-4 grid gap-x-6 gap-y-3 sm:grid-cols-[180px_minmax(0,1fr)]">
            <dt class="font-semibold text-neutral">URL</dt>
            <dd><code class="break-all">{inbound_url(@environment, @provider)}</code></dd>
            <dt class="font-semibold text-neutral">Usuário</dt>
            <dd><code>{Apps.inbound_username()}</code></dd>
            <dt class="font-semibold text-neutral">Senha</dt>
            <dd><code class="break-all">{@config.inbound_password}</code></dd>
          </dl>
          <.button
            phx-click="regenerate_inbound"
            data-confirm={"A senha atual deixa de valer. O Courier recadastra o webhook no #{ChannelConfig.provider_label(@provider)}. Continuar?"}
          >
            Gerar nova senha
          </.button>
        </details>
      </.card_section>
    </Layouts.app>
    """
  end
end
