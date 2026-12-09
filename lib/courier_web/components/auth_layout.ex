defmodule CourierWeb.AuthLayout do
  use CourierWeb, :html

  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def auth_layout(assigns) do
    ~H"""
    <div class="grid min-h-screen bg-base-100 lg:grid-cols-[30fr_70fr]">
      <div class="flex items-center justify-center px-4 py-10">
        <div class="w-full max-w-sm space-y-6">
          <.link navigate={~p"/"} class="flex w-fit items-center gap-2 text-lg font-semibold">
            <.simbolo class="h-6 w-5" /> Courier
          </.link>

          {render_slot(@inner_block)}
        </div>
      </div>

      <div
        class="relative hidden overflow-hidden bg-[#111111] text-white dark:border-l dark:border-[#2E2E2E] lg:flex lg:items-end"
        aria-hidden="true"
      >
        <.simbolo class="absolute -top-28 -right-24 h-[36rem] w-auto" />
        <div class="relative max-w-xl space-y-4 p-16">
          <p class="font-display text-5xl leading-tight font-semibold [text-wrap:balance]">
            Todo e-mail dos sistemas da Setbox passa por aqui.
          </p>
          <p class="text-lg text-[#A8A8A8]">
            Envio por API, entrega pelo provider de cada ambiente e o evento de volta para a aplicação.
          </p>
        </div>
      </div>
    </div>

    <CourierWeb.Layouts.flash_group flash={@flash} />
    """
  end

  def portal_button(assigns) do
    assigns = assign(assigns, :configured, Courier.Connectors.Portal.configured?())

    ~H"""
    <a :if={@configured} href={~p"/auth/portal"} class="btn btn-sm btn-primary w-full">
      Entrar pelo portal da Setbox
    </a>
    <p
      :if={!@configured}
      id="portal-unavailable"
      class="rounded-box border border-base-300 border-l-4 border-l-error p-4 text-sm"
    >
      A entrada pelo portal não está configurada. Defina PORTAL_PUBLIC_KEY.
    </p>
    """
  end
end
