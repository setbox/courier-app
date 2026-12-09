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

    {:ok,
     socket
     |> assign(:page_title, "E-mail · #{environment.name}")
     |> assign(:environment, environment)
     |> assign(:active, active)
     |> assign(:config, config)
     |> assign_form(Apps.change_email_config(config))}
  end

  @impl true
  def handle_event("validate", %{"channel_config" => params}, socket) do
    provider = provider(params["provider"]) || socket.assigns.provider

    if provider == socket.assigns.provider do
      changeset = Apps.change_email_config(socket.assigns.config, params)
      {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
    else
      config = Apps.email_config_for_edit(socket.assigns.environment, provider)

      {:noreply,
       socket |> assign(:config, config) |> assign_form(Apps.change_email_config(config))}
    end
  end

  def handle_event("save", %{"channel_config" => params}, socket) do
    environment = socket.assigns.environment
    inbound_url = inbound_url(environment, params["provider"])

    case Apps.save_email_config(environment, params, inbound_url) do
      {:ok, config} ->
        {:noreply,
         socket
         |> put_flash(flash_kind(config), saved_message(config, socket.assigns.active))
         |> push_navigate(to: ~p"/apps/#{environment.app}/environments/#{environment}")}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  defp provider(value),
    do: Enum.find(ChannelConfig.providers(), &(Atom.to_string(&1) == value))

  defp inbound_url(environment, "brevo"), do: url(~p"/webhooks/brevo/#{environment}")
  defp inbound_url(environment, _provider), do: url(~p"/webhooks/postmark/#{environment}")

  defp assign_form(socket, changeset) do
    socket
    |> assign(:form, to_form(changeset))
    |> assign(:provider, Ecto.Changeset.get_field(changeset, :provider) || :postmark)
  end

  defp provider_options do
    Enum.map(ChannelConfig.providers(), &{ChannelConfig.provider_label(&1), &1})
  end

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

  defp token_label(:postmark), do: "Server API Token"
  defp token_label(:brevo), do: "API Key"
  defp token_label(_provider), do: "API Token"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:apps}>
      <.back_link navigate={~p"/apps/#{@environment.app}/environments/#{@environment}"}>
        {@environment.app.name} / {@environment.name}
      </.back_link>

      <.header>
        E-mail
        <:subtitle>
          Cada provider guarda a própria credencial e remetente. Salvar não muda qual está em uso.
        </:subtitle>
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
            field={@form[:provider]}
            type="select"
            label="Provider"
            options={provider_options()}
          />
          <p :if={@provider == :sandbox} class="col-span-full mb-2 text-sm text-neutral">
            O Courier guarda o e-mail e não envia: o conteúdo fica na tela de E-mails.
          </p>
          <p :if={@provider == :brevo} class="col-span-full mb-2 text-sm text-neutral">
            Rastreio de abertura e clique é ligado na conta do Brevo.
          </p>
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
    </Layouts.app>
    """
  end
end
