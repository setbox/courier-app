defmodule CourierWeb.Layouts do
  use CourierWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  attr :current_scope, :map, default: nil
  attr :active, :atom, default: nil
  attr :apps, :list, default: []
  attr :app, :map, default: nil
  slot :inner_block, required: true

  def app(assigns) do
    area = Enum.find(areas(), &(assigns.active in &1.keys))
    itens = itens(area, assigns)
    selected = Enum.find(itens, & &1.active)

    assigns =
      assign(assigns,
        areas: areas(),
        area: area,
        itens: itens,
        current_label:
          if(assigns.active == :dashboard, do: "Painel", else: selected && selected.label)
      )

    ~H"""
    <div class="flex flex-col md:min-h-screen md:flex-row">
      <nav
        aria-label="Áreas"
        class="trilho flex shrink-0 items-center gap-1 overflow-x-auto p-2 md:w-16 md:flex-col md:overflow-visible md:py-4"
      >
        <.link
          navigate={~p"/"}
          class="trilho-marca flex h-10 w-10 shrink-0 items-center justify-center md:mb-3"
          aria-label="Painel do Courier"
          aria-current={@active == :dashboard && "page"}
        >
          <.simbolo class="h-7 w-6" />
        </.link>
        <.link
          :for={area <- @areas}
          navigate={area.path}
          aria-current={@area == area && "page"}
          data-tip={area.label}
          class={[
            "tooltip tooltip-right flex h-10 w-10 shrink-0 items-center justify-center rounded-field",
            @area == area && "trilho-ativo"
          ]}
        >
          <.icon name={area.icon} class="size-5 shrink-0" />
          <span class="sr-only">{area.label}</span>
        </.link>
      </nav>

      <aside
        :if={@area}
        aria-label={@area.label}
        class="shrink-0 border-b border-base-300 bg-base-100 md:w-60 md:border-r md:border-b-0"
      >
        <div class="flex h-16 items-center gap-2 border-b border-base-300 px-4">
          <span class="truncate font-semibold">Courier</span>
          <span class="text-base-content/40" aria-hidden="true">/</span>
          <span class="truncate font-bold">{@area.label}</span>
        </div>
        <div class="p-3">
          <.nav_lateral>
            <:item
              :for={item <- @itens}
              navigate={item.path}
              active={item.active}
              icon={item.icon}
            >
              {item.label}
            </:item>
          </.nav_lateral>
          <p :if={@itens == []} class="px-3 py-2 text-sm text-base-content/70">
            Nenhuma aplicação cadastrada.
          </p>
          <div
            :if={@active == :apps and @itens != []}
            class="mt-2 border-t border-base-300 pt-2"
          >
            <.link
              id="new-app"
              navigate={~p"/apps/new"}
              class="flex items-center gap-2 rounded-field px-3 py-2 text-sm font-semibold text-base-content/70 hover:bg-base-200"
            >
              <.icon name="ti-plus" class="size-4 shrink-0" /> Nova aplicação
            </.link>
          </div>
        </div>
      </aside>

      <div class="flex min-w-0 flex-1 flex-col">
        <header class="navbar h-16 min-h-16 gap-4 border-b border-base-300 bg-base-100 px-4 sm:px-6 lg:px-8">
          <nav aria-label="Você está em" class="flex min-w-0 flex-1 items-center gap-2 text-sm">
            <span class="font-semibold text-base-content/70">
              {(@area && @area.label) || "Courier"}
            </span>
            <span :if={@current_label} aria-hidden="true" class="text-base-content/40">/</span>
            <span :if={@current_label} class="truncate font-bold">{@current_label}</span>
          </nav>
          <div class="flex flex-none items-center gap-2">
            <.theme_toggle />
            <.app_switcher :if={@current_scope} current="courier" />
            <div :if={@current_scope} class="dropdown dropdown-end">
              <div
                tabindex="0"
                role="button"
                aria-label="Menu da conta"
                class="flex size-9 cursor-pointer items-center justify-center rounded-full bg-accent/15 text-sm font-extrabold uppercase"
              >
                {String.first(@current_scope.user.email)}
              </div>
              <ul
                tabindex="0"
                class="dropdown-content menu z-40 mt-2 w-64 rounded-box border border-base-300 bg-base-100 p-2"
              >
                <li class="menu-title">
                  <span class="block truncate font-normal">{@current_scope.user.email}</span>
                </li>
                <li><.link href={~p"/logout"} method="delete">Sair</.link></li>
              </ul>
            </div>
          </div>
        </header>
        <main class="min-w-0 flex-1 px-4 py-8 sm:px-6 lg:px-8">
          <div class="flex flex-col gap-4">
            {render_slot(@inner_block)}
          </div>
        </main>
      </div>
    </div>
    <.flash_group flash={@flash} />
    """
  end

  defp areas do
    [
      %{keys: [:apps], label: "Aplicações", icon: "ti-apps", path: ~p"/apps"},
      %{
        keys: [:providers, :mcp, :audit],
        label: "Ajustes",
        icon: "ti-settings",
        path: ~p"/providers"
      }
    ]
  end

  defp itens(%{keys: [:apps]}, %{apps: apps, app: current}) do
    for app <- apps do
      %{
        label: app.name,
        path: ~p"/apps/#{app}",
        icon: nil,
        active: current != nil and app.id == current.id
      }
    end
  end

  defp itens(%{keys: [:providers, :mcp, :audit]}, %{active: active}) do
    [
      %{
        label: "Providers",
        path: ~p"/providers",
        icon: "ti-plug-connected",
        active: active == :providers
      },
      %{
        label: "Acesso pelo MCP",
        path: ~p"/mcp-acesso",
        icon: "ti-key",
        active: active == :mcp
      },
      %{
        label: "Auditoria",
        path: ~p"/auditoria",
        icon: "ti-lock-search",
        active: active == :audit
      }
    ]
  end

  defp itens(nil, _assigns), do: []

  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite" class="toast toast-bottom toast-end z-50">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:warning} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title="Sem conexão"
        phx-disconnected={show(".phx-client-error #client-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Tentando reconectar <.icon name="ti-refresh" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title="Algo deu errado"
        phx-disconnected={show(".phx-server-error #server-error") |> JS.remove_attribute("hidden")}
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        Tentando reconectar <.icon name="ti-refresh" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  def theme_toggle(assigns) do
    ~H"""
    <button
      type="button"
      class="theme-toggle btn btn-ghost btn-sm btn-square"
      phx-click={JS.dispatch("phx:toggle-theme")}
      aria-label="Alternar tema claro e escuro"
      title="Alternar tema"
    >
      <span class="relative flex size-5 items-center justify-center">
        <.icon name="ti-sun" class="theme-toggle__sol absolute size-5" />
        <.icon name="ti-moon" class="theme-toggle__lua absolute size-5" />
      </span>
    </button>
    """
  end

  attr :current, :string, required: true

  def app_switcher(assigns) do
    assigns = assign(assigns, :apps, setbox_apps())

    ~H"""
    <div class="dropdown dropdown-end">
      <div
        tabindex="0"
        role="button"
        aria-label="Aplicativos Setbox"
        aria-haspopup="menu"
        class="btn btn-ghost btn-sm btn-square"
      >
        <.icon name="ti-grid-dots" class="size-5" />
      </div>
      <nav
        tabindex="0"
        aria-label="Aplicativos Setbox"
        class="dropdown-content z-40 mt-2 w-78 rounded-box border border-base-300 bg-base-100 p-3 shadow-lg"
      >
        <p class="rotulo px-2 pb-2">Aplicativos Setbox</p>
        <ul class="grid grid-cols-3 gap-1">
          <li :for={app <- @apps}>
            <a
              id={"setbox-app-#{app.key}"}
              href={app.url}
              target="_blank"
              rel="noopener"
              aria-current={app.key == @current && "page"}
              class={[
                "flex flex-col items-center gap-2 rounded-field px-1 py-3 text-sm hover:bg-base-200",
                if(app.key == @current, do: "bg-accent/12 font-extrabold", else: "font-semibold")
              ]}
            >
              <span class="flex size-11 items-center justify-center rounded-field border border-base-300 bg-base-200">
                <.icon name={app.icon} class="size-5" />
              </span>
              {app.name}
            </a>
          </li>
        </ul>
        <a
          id="setbox-app-portal"
          href="https://portal.setbox.com.br"
          target="_blank"
          rel="noopener"
          class="mt-2 flex items-center gap-3 rounded-field border-t border-base-300 p-2 pt-3 hover:bg-base-200"
        >
          <span class="flex size-9 items-center justify-center rounded-field border border-base-300 bg-base-200">
            <.icon name="ti-layout-dashboard" class="size-5" />
          </span>
          <span class="flex flex-col">
            <span class="text-sm font-bold">Portal</span>
            <span class="text-xs text-base-content/70">Todos os sistemas e serviços</span>
          </span>
        </a>
      </nav>
    </div>
    """
  end

  defp setbox_apps do
    [
      %{key: "courier", name: "Courier", icon: "ti-mail", url: "https://courier.setbox.com.br"},
      %{key: "crm", name: "CRM", icon: "ti-address-book", url: "https://crm.setbox.com.br"},
      %{key: "grade", name: "Grade", icon: "ti-calendar", url: "https://grade.setbox.com.br"},
      %{key: "one", name: "One", icon: "ti-credit-card", url: "https://one.setbox.com.br"},
      %{
        key: "vitrine",
        name: "Vitrine",
        icon: "ti-building-store",
        url: "https://vitrine.setbox.com.br"
      }
    ]
  end
end
