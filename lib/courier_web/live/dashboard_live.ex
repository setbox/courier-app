defmodule CourierWeb.DashboardLive do
  use CourierWeb, :live_view

  import CourierWeb.AppComponents
  import CourierWeb.ChartComponents

  alias Courier.Core.Apps
  alias Courier.Core.Apps.{ChannelConfig, Environment}
  alias Courier.Core.Stats
  alias CourierWeb.Format

  @periods [
    {"7d", :days_7, "7 dias"},
    {"30d", :days_30, "30 dias"},
    {"12m", :months_12, "12 meses"}
  ]
  @months ~w(jan fev mar abr mai jun jul ago set out nov dez)

  @volume [
    %{key: :sent, label: "Enviados", class: "text-accent"},
    %{key: :delivered, label: "Entregues", class: "text-info"}
  ]

  @problems [
    %{key: :failed, label: "Com erro", class: "text-accent"},
    %{key: :not_found, label: "Não encontrado", class: "text-info"},
    %{key: :bounced, label: "Devolvidos", class: "text-success"},
    %{key: :spam, label: "Spam", class: "text-warning"}
  ]

  @provider_classes %{postmark: "text-accent", brevo: "text-info", sandbox: "text-success"}
  @categories [
    {"transactional", :transactional, "Transacional"},
    {"marketing", :marketing, "Marketing"}
  ]

  @impl true
  def mount(params, _session, socket) do
    app = if socket.assigns.live_action == :app, do: Apps.get_app!(params["app_id"])

    {:ok,
     socket
     |> assign(:page_title, if(app, do: "Painel · #{app.name}", else: "Painel"))
     |> assign(:app, app)
     |> assign(:environments, Apps.list_environments_with_deleted())
     |> assign(:hidden, MapSet.new())}
  end

  @impl true
  def handle_params(params, _url, socket) do
    {code, period, _label} = List.keyfind(@periods, params["period"], 0, Enum.at(@periods, 1))

    app_id = blank_to_nil(params["app_id"])

    environments =
      Enum.filter(
        socket.assigns.environments,
        &(&1.app_id == app_id and not Environment.deleted?(&1))
      )

    environment_id =
      Enum.find_value(environments, &(&1.id == params["environment_id"] && &1.id))

    categories = categories(params["category"])

    filters = %{
      environment_id: environment_id,
      environment_ids: environment_id == nil && app_id && app_environment_ids(socket, app_id),
      category: categories
    }

    series = Stats.series(period, filters)

    params =
      params
      |> Map.take(["app_id", "environment_id", "category"])
      |> Map.reject(fn {_key, value} -> value in [nil, "", []] end)

    list_params = list_params(params, categories)

    {:noreply,
     socket
     |> assign(:period, code)
     |> assign(:params, params)
     |> assign(:filter_form, to_form(params, as: :filters))
     |> assign(:app_id, app_id)
     |> assign(:environment_id, environment_id)
     |> assign(:app_environments, environments)
     |> assign(:categories, categories)
     |> assign(:series, series)
     |> assign(:labels, Enum.map(series.buckets, &label(&1, series.bucket)))
     |> assign(:links, links(series, list_params))
     |> assign(:pending_path, pending_path(series.buckets, list_params))
     |> assign(:problem_links, links(series, Map.put(list_params, "status", "problem")))}
  end

  defp app_environment_ids(socket, app_id) do
    for env <- socket.assigns.environments, env.app_id == app_id, do: env.id
  end

  defp categories("none"), do: []

  defp categories(values) do
    picked = for {code, category, _label} <- @categories, code in List.wrap(values), do: category
    if picked == [], do: Enum.map(@categories, &elem(&1, 1)), else: picked
  end

  defp apps(environments) do
    environments |> Enum.map(& &1.app) |> Enum.uniq_by(& &1.id)
  end

  @impl true
  def handle_event("filter", %{"filters" => filters}, socket) do
    app = socket.assigns.app
    filters = if app, do: Map.put(filters, "app_id", app.id), else: filters

    filters =
      if filters["app_id"] != socket.assigns.params["app_id"],
        do: Map.delete(filters, "environment_id"),
        else: filters

    category = Enum.reject(List.wrap(filters["category"]), &(&1 == ""))

    category =
      cond do
        category == [] -> "none"
        length(category) == length(@categories) -> []
        true -> category
      end

    params =
      filters
      |> Map.take(["app_id", "environment_id"])
      |> Map.put("category", category)
      |> Map.reject(fn {_key, value} -> value in [nil, "", []] end)
      |> Map.put("period", socket.assigns.period)

    {:noreply, push_patch(socket, to: dashboard_path(app, params))}
  end

  def handle_event("toggle_series", %{"key" => key}, socket) do
    key = String.to_existing_atom(key)
    hidden = socket.assigns.hidden

    hidden =
      if MapSet.member?(hidden, key),
        do: MapSet.delete(hidden, key),
        else: MapSet.put(hidden, key)

    {:noreply, assign(socket, :hidden, hidden)}
  end

  defp dashboard_path(nil, params), do: ~p"/?#{params}"
  defp dashboard_path(app, params), do: ~p"/apps/#{app}?#{Map.delete(params, "app_id")}"

  defp blank_to_nil(value) when value in [nil, ""], do: nil
  defp blank_to_nil(value), do: value

  defp label(date, :day), do: Calendar.strftime(date, "%d/%m")
  defp label(date, :month), do: Enum.at(@months, date.month - 1)

  defp list_params(params, [category]), do: Map.put(params, "category", category)
  defp list_params(params, _categories), do: Map.delete(params, "category")

  defp links(series, params),
    do: Enum.map(series.buckets, &link_to_emails(&1, series.bucket, params))

  defp link_to_emails(date, bucket, params),
    do: %{title: full_label(date, bucket), to: emails_path(date, bucket, params)}

  defp full_label(date, :day), do: Calendar.strftime(date, "%d/%m/%Y")
  defp full_label(date, :month), do: "#{label(date, :month)}/#{date.year}"

  defp emails_path(date, bucket, params),
    do: ~p"/emails?#{emails_query(date, bucket, params)}"

  defp emails_query(date, bucket, params) do
    last = if bucket == :month, do: Date.end_of_month(date), else: date

    Map.merge(params, %{
      "from_date" => "#{date}T00:00",
      "to_date" => "#{last}T23:59"
    })
  end

  defp pending_path(buckets, params) do
    query =
      Map.merge(params, %{
        "status" => "sent",
        "from_date" => "#{List.first(buckets)}T00:00",
        "to_date" => "#{Stats.today()}T23:59"
      })

    ~p"/emails?#{query}"
  end

  defp with_values(definitions, points) do
    Enum.map(
      definitions,
      &Map.put(&1, :values, Enum.map(points, fn p -> Map.fetch!(p, &1.key) end))
    )
  end

  defp provider_series(by_provider) do
    for provider <- ChannelConfig.providers(),
        values = Map.get(by_provider, provider, []),
        Enum.sum(values) > 0 do
      %{
        key: provider,
        label: ChannelConfig.provider_label(provider),
        class: Map.fetch!(@provider_classes, provider),
        values: values
      }
    end
  end

  defp kpis(totals, pending_path) do
    [
      {"Enviados", :sent, "aceitos pelo provider"},
      {"Entregues", :delivered, nil},
      {"Sem confirmação", :pending, nil},
      {"Com erro", :failed, nil},
      {"Não encontrado", :not_found, nil},
      {"Devolvidos", :bounced, nil},
      {"Spam", :spam, nil}
    ]
    |> Enum.map(fn {label, key, note} ->
      %{
        label: label,
        to: if(key == :pending, do: pending_path),
        value: Format.number(Map.fetch!(totals, key)),
        share: note || "#{Format.percent(Map.fetch!(totals, key), totals.sent)} dos enviados"
      }
    end)
  end

  defp categories_options, do: @categories

  defp subtitle("7d"), do: "Últimos 7 dias, por dia"
  defp subtitle("30d"), do: "Últimos 30 dias, por dia"
  defp subtitle("12m"), do: "Últimos 12 meses, por mês"

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:periods, @periods)
      |> assign(:volume, with_values(@volume, assigns.series.points))
      |> assign(:problems, with_values(@problems, assigns.series.points))
      |> assign(:providers, provider_series(assigns.series.by_provider))
      |> assign(:kpis, kpis(assigns.series.totals, assigns.pending_path))

    ~H"""
    <Layouts.app
      flash={@flash}
      current_scope={@current_scope}
      active={:dashboard}
      apps={@nav_apps}
      app={@app}
    >
      <.app_header :if={@app} app={@app} aba={:dashboard} />

      <.header :if={is_nil(@app)}>
        Painel
        <:subtitle>{subtitle(@period)}</:subtitle>
      </.header>

      <.empty_state :if={@nav_apps == []} icon="ti-apps" title="Nenhuma aplicação cadastrada.">
        Use Nova aplicação para cadastrar a primeira, com os ambientes e o token de envio.
      </.empty_state>

      <div :if={@nav_apps != []} class="flex flex-col gap-4">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <.form
            for={@filter_form}
            id="dashboard_filters"
            phx-change="filter"
            class="flex flex-wrap items-center gap-2"
          >
            <select
              :if={is_nil(@app)}
              name="filters[app_id]"
              class="select w-52"
              aria-label="Aplicação"
            >
              <option value="">Todas as aplicações</option>
              <option :for={app <- apps(@environments)} value={app.id} selected={@app_id == app.id}>
                {app.name}
              </option>
            </select>
            <select
              name="filters[environment_id]"
              class="select w-44"
              aria-label="Ambiente"
              disabled={is_nil(@app_id)}
            >
              <option value="">Todos os ambientes</option>
              <option
                :for={env <- @app_environments}
                value={env.id}
                selected={@environment_id == env.id}
              >
                {env.name}
              </option>
            </select>
            <fieldset class="flex items-center gap-4 px-2">
              <legend class="sr-only">Categorias</legend>
              <input type="hidden" name="filters[category][]" value="" />
              <label
                :for={{code, category, label} <- categories_options()}
                class="flex min-h-11 cursor-pointer items-center gap-2 text-sm"
              >
                <input
                  type="checkbox"
                  name="filters[category][]"
                  value={code}
                  checked={category in @categories}
                  class="checkbox checkbox-sm"
                />
                {label}
              </label>
            </fieldset>
          </.form>
          <.segmentos label="Período">
            <:item
              :for={{code, _period, label} <- @periods}
              patch={dashboard_path(@app, Map.put(@params, "period", code))}
              active={code == @period}
            >
              {label}
            </:item>
          </.segmentos>
        </div>

        <div id="kpis" class="grid gap-4 sm:grid-cols-4 xl:grid-cols-7">
          <.card :for={k <- @kpis} class="flex flex-col gap-1.5 p-4">
            <span class="text-xs font-semibold text-neutral">{k.label}</span>
            <span class="tabular text-2xl leading-tight font-semibold">
              <.link
                :if={k.to}
                navigate={k.to}
                class="hover:underline"
                aria-label={"#{k.label}: #{k.value}. Ver e-mails"}
              >
                {k.value}
              </.link>
              <span :if={is_nil(k.to)}>{k.value}</span>
            </span>
            <span class="tabular text-xs text-neutral">{k.share}</span>
          </.card>
        </div>

        <.card class="space-y-3 p-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 class="text-base font-semibold">Volume de envio</h2>
              <p class="text-xs text-neutral">Aceitos pelo provider e entregues ao destinatário</p>
            </div>
            <.chart_legend series={@volume} hidden={@hidden} />
          </div>
          <.line_chart
            id="chart-volume"
            label="Gráfico de linha: enviados e entregues no período"
            labels={@labels}
            links={@links}
            series={@volume}
            hidden={@hidden}
          />
        </.card>

        <.card class="space-y-3 p-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 class="text-base font-semibold">Problemas de entrega</h2>
              <p class="text-xs text-neutral">
                Recusa do provider, endereço não encontrado, outras devoluções e marcação como spam
              </p>
            </div>
            <.chart_legend series={@problems} hidden={@hidden} />
          </div>
          <.line_chart
            id="chart-problems"
            label="Gráfico de linha: com erro, não encontrado, devolvidos e spam no período"
            labels={@labels}
            links={@problem_links}
            series={@problems}
            hidden={@hidden}
            height={220}
          />
        </.card>

        <.card class="space-y-3 p-4">
          <div class="flex flex-wrap items-center justify-between gap-3">
            <div>
              <h2 class="text-base font-semibold">Por provider</h2>
              <p class="text-xs text-neutral">
                E-mails enviados por provider; o total do período vai na legenda
              </p>
            </div>
            <.chart_legend
              series={@providers}
              hidden={@hidden}
              totals={Map.new(@providers, &{&1.key, Enum.sum(&1.values)})}
            />
          </div>
          <.line_chart
            id="chart-providers"
            label="Gráfico de linha: enviados por provider no período"
            labels={@labels}
            links={@links}
            series={@providers}
            hidden={@hidden}
            height={220}
          />
        </.card>
      </div>
    </Layouts.app>
    """
  end
end
