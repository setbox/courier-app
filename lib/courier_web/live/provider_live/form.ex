defmodule CourierWeb.ProviderLive.Form do
  use CourierWeb, :live_view

  alias Courier.Core.Apps
  alias Courier.Core.Apps.{ChannelConfig, Provider}

  @impl true
  def mount(params, _session, socket) do
    {:ok, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    provider = %Provider{}

    socket
    |> assign(:page_title, "Novo provider")
    |> assign(:provider, provider)
    |> assign(:adapters, Apps.unregistered_adapters())
    |> assign(:form, to_form(Apps.change_provider(provider)))
  end

  defp apply_action(socket, :edit, %{"id" => id}) do
    provider = Apps.get_provider!(id)

    socket
    |> assign(:page_title, ChannelConfig.provider_label(provider.adapter))
    |> assign(:provider, provider)
    |> assign(:adapters, [])
    |> assign(:form, to_form(Apps.change_provider(provider)))
  end

  @impl true
  def handle_event("validate", %{"provider" => params}, socket) do
    changeset = Apps.change_provider(socket.assigns.provider, params)
    {:noreply, assign(socket, :form, to_form(changeset, action: :validate))}
  end

  def handle_event("save", %{"provider" => params}, socket) do
    result =
      case socket.assigns.live_action do
        :new -> Apps.create_provider(params)
        :edit -> Apps.update_provider(socket.assigns.provider, params)
      end

    case result do
      {:ok, _provider} ->
        {:noreply,
         socket
         |> put_flash(:info, "Provider salvo.")
         |> push_navigate(to: ~p"/providers")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} active={:providers}>
      <.back_link navigate={~p"/providers"}>Providers</.back_link>

      <.header>
        {@page_title}
        <:subtitle>Sem credencial: cada ambiente configura a sua.</:subtitle>
      </.header>

      <.card class="p-4">
        <.form
          for={@form}
          id="provider_form"
          phx-change="validate"
          phx-submit="save"
          class="grid gap-x-4"
        >
          <.input
            :if={@live_action == :new}
            field={@form[:adapter]}
            type="select"
            label="Integração"
            prompt="Escolha a integração"
            options={Enum.map(@adapters, &{ChannelConfig.provider_label(&1), &1})}
            required
          />
          <.input field={@form[:description]} type="textarea" label="Descrição" required />
          <.acoes class="mt-2">
            <.button navigate={~p"/providers"}>Cancelar</.button>
            <.button variant="primary" phx-disable-with="Salvando...">Salvar</.button>
          </.acoes>
        </.form>
      </.card>
    </Layouts.app>
    """
  end
end
