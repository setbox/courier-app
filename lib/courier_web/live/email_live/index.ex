defmodule CourierWeb.EmailLive.Index do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents

  alias Courier.Core.{Apps, Emails}
  alias CourierWeb.Format

  @filters ~w(status to from_date to_date)

  @impl true
  def mount(%{"app_id" => app_id, "environment_id" => environment_id}, _session, socket) do
    environment = Apps.get_environment!(app_id, environment_id)

    {:ok,
     socket
     |> assign(:page_title, "E-mails · #{environment.app.name} · #{environment.name}")
     |> assign(:environment, environment)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters = Map.take(params, @filters)
    {emails, next_cursor} = Emails.list_emails(to_keyword(socket.assigns.environment, filters))

    {:noreply,
     socket
     |> assign(:filters, filters)
     |> assign(:filter_form, to_form(filters, as: "filters"))
     |> assign(:emails, emails)
     |> assign(:next_cursor, next_cursor)}
  end

  @impl true
  def handle_event("filter", %{"filters" => filters}, socket) do
    query = filters |> Map.take(@filters) |> Enum.reject(fn {_k, v} -> v in ["", "false"] end)
    environment = socket.assigns.environment

    {:noreply,
     push_patch(socket,
       to: ~p"/apps/#{environment.app}/environments/#{environment}/emails?#{query}"
     )}
  end

  def handle_event("more", _params, socket) do
    {emails, next_cursor} =
      Emails.list_emails(to_keyword(socket.assigns.environment, socket.assigns.filters),
        cursor: socket.assigns.next_cursor
      )

    {:noreply,
     socket
     |> assign(:emails, socket.assigns.emails ++ emails)
     |> assign(:next_cursor, next_cursor)}
  end

  defp to_keyword(environment, filters) do
    filters
    |> Enum.map(fn
      {"from_date", value} -> {:from_date, Format.parse_local(value)}
      {"to_date", value} -> {:to_date, Format.parse_local(value, :end)}
      {key, value} -> {String.to_existing_atom(key), value}
    end)
    |> Enum.concat(environment_id: environment.id)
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
      active={:apps}
      apps={@nav_apps}
      app={@environment.app}
    >
      <.environment_header environment={@environment} aba={:emails} />

      <.card class="p-4">
        <.form
          for={@filter_form}
          id="filter_form"
          phx-change="filter"
          phx-submit="filter"
          class="grid gap-x-4 sm:grid-cols-2 lg:grid-cols-4"
        >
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
        </.form>
      </.card>

      <.empty_state :if={@emails == []} icon="ti-mail" title="Nenhum e-mail encontrado.">
        Mude os filtros ou envie pela API, com o token deste ambiente.
      </.empty_state>

      <.card :if={@emails != []} id="emails">
        <.link
          :for={email <- @emails}
          id={"email-#{email.id}"}
          navigate={~p"/apps/#{@environment.app}/emails/#{email}"}
          class="flex flex-wrap items-center gap-x-4 gap-y-1 border-t border-base-300 px-4 py-2.5 first:border-t-0 hover:bg-base-200"
        >
          <div class="min-w-0 flex-[1_1_360px] space-y-0.5">
            <span class="block truncate font-bold">{email.subject}</span>
            <p class="truncate text-xs text-neutral">
              {recipients(email)}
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
