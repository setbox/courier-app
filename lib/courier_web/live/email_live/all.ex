defmodule CourierWeb.EmailLive.All do
  use CourierWeb, :live_view

  alias Courier.Core.{Apps, Emails}
  alias Courier.Core.Apps.Environment
  alias CourierWeb.Format

  @filters ~w(app_id environment_id status to from_date to_date hide_local)

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "E-mails")
     |> assign(:environments, Apps.list_environments_with_deleted())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = params |> Map.take(@filters) |> with_app(socket.assigns.environments)
    {emails, next_cursor} = Emails.list_emails(to_keyword(filters))

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:app, Enum.find(socket.assigns.nav_apps, &(&1.id == filters["app_id"])))
     |> assign(:filter_form, to_form(filters, as: "filters"))
     |> assign(:emails, emails)
     |> assign(:next_cursor, next_cursor)}
  end

  @impl true
  def handle_event("filter", %{"filters" => filters}, socket) do
    filters =
      if blank_to_nil(filters["app_id"]) != socket.assigns.filters["app_id"],
        do: Map.delete(filters, "environment_id"),
        else: filters

    query = filters |> Map.take(@filters) |> Enum.reject(fn {_k, v} -> v in ["", "false"] end)
    {:noreply, push_patch(socket, to: ~p"/emails?#{query}")}
  end

  def handle_event("more", _params, socket) do
    {emails, next_cursor} =
      Emails.list_emails(to_keyword(socket.assigns.filters), cursor: socket.assigns.next_cursor)

    {:noreply,
     socket
     |> assign(:emails, socket.assigns.emails ++ emails)
     |> assign(:next_cursor, next_cursor)}
  end

  defp to_keyword(filters) do
    filters
    |> Enum.reject(fn {_key, value} -> value == "" end)
    |> Enum.map(fn
      {"from_date", value} -> {:from_date, Format.parse_local(value)}
      {"to_date", value} -> {:to_date, Format.parse_local(value, :end)}
      {"hide_local", value} -> {:hide_local, value == "true"}
      {key, value} -> {String.to_existing_atom(key), value}
    end)
  end

  defp with_app(%{"environment_id" => id} = filters, environments) do
    case Enum.find(environments, &(&1.id == id)) do
      nil -> filters
      environment -> Map.put(filters, "app_id", environment.app_id)
    end
  end

  defp with_app(filters, _environments), do: filters

  defp blank_to_nil(""), do: nil
  defp blank_to_nil(value), do: value

  defp app_options(environments, app) do
    apps =
      environments
      |> Enum.map(& &1.app)
      |> Enum.concat(List.wrap(app))
      |> Enum.uniq_by(& &1.id)
      |> Enum.sort_by(& &1.name)

    [{"Todas as aplicações", ""} | Enum.map(apps, &{&1.name, &1.id})]
  end

  defp environment_options(environments, app_id) do
    environments =
      Enum.filter(environments, &(&1.app_id == app_id and not Environment.deleted?(&1)))

    [{"Todos os ambientes", ""} | Enum.map(environments, &{&1.name, &1.id})]
  end

  defp status_options do
    [
      {"Todos os status", ""}
      | Enum.map(Courier.Core.Emails.Email.statuses(), &{Format.email_status(&1), &1})
    ]
  end

  defp recipients(email) do
    email.recipients |> Enum.filter(&(&1.kind == :to)) |> Enum.map_join(", ", & &1.address)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:dashboard}
      apps={@nav_apps}
      app={@app}
    >
      <.back_link navigate={if @app, do: ~p"/apps/#{@app}", else: ~p"/"}>
        {if @app, do: @app.name, else: "Painel"}
      </.back_link>

      <.header>
        E-mails
        <:subtitle>
          {if @app, do: "De #{@app.name}", else: "De todas as aplicações"}, nos últimos 90 dias.
        </:subtitle>
      </.header>

      <.card class="p-4">
        <.form
          for={@filter_form}
          id="filter_form"
          phx-change="filter"
          phx-submit="filter"
          class="grid gap-x-4 sm:grid-cols-2 lg:grid-cols-3"
        >
          <.input
            field={@filter_form[:app_id]}
            type="select"
            label="Aplicação"
            options={app_options(@environments, @app)}
          />
          <.input
            field={@filter_form[:environment_id]}
            type="select"
            label="Ambiente"
            options={environment_options(@environments, @filters["app_id"])}
            disabled={blank_to_nil(@filters["app_id"]) == nil}
          />
          <.input
            field={@filter_form[:status]}
            type="select"
            label="Status"
            options={status_options()}
          />
          <.input field={@filter_form[:to]} type="email" label="Destinatário" phx-debounce="400" />
          <.input
            field={@filter_form[:from_date]}
            type="datetime-local"
            label="De"
            phx-debounce="blur"
          />
          <.input
            field={@filter_form[:to_date]}
            type="datetime-local"
            label="Até"
            phx-debounce="blur"
          />
          <.input
            field={@filter_form[:hide_local]}
            type="checkbox"
            label="Esconder o ambiente local"
          />
        </.form>
      </.card>

      <.empty_state :if={@emails == []} icon="ti-mail" title="Nenhum e-mail encontrado.">
        Mude os filtros ou envie pela API, com o token de um ambiente.
      </.empty_state>

      <.card :if={@emails != []} id="emails">
        <.link
          :for={email <- @emails}
          id={"email-#{email.id}"}
          navigate={~p"/apps/#{email.environment.app}/emails/#{email}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_360px] space-y-0.5">
            <span class="block truncate font-bold">{email.subject}</span>
            <p class="truncate text-xs text-neutral">
              {recipients(email)} · {email.environment.app.name} / {email.environment.name}
            </p>
          </div>
          <span class="tabular text-sm text-neutral">{Format.datetime(email.inserted_at)}</span>
          <.pilula estado={Format.estado(email.status)}>{Format.email_status(email.status)}</.pilula>
          <.icon name="ti-chevron-right" class="size-5 text-neutral" />
        </.link>
      </.card>

      <div :if={@next_cursor} class="flex justify-center">
        <.button phx-click="more">Carregar mais</.button>
      </div>
    </Layouts.app>
    """
  end
end
