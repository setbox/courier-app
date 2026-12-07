defmodule CourierWeb.AuthLayout do
  use CourierWeb, :html

  attr :flash, :map, default: %{}
  slot :inner_block, required: true

  def auth_layout(assigns) do
    ~H"""
    <div class="grid min-h-screen bg-base-100 lg:grid-cols-[30fr_70fr]">
      <div class="flex items-center justify-center px-4 py-10">
        <div class="w-full max-w-sm space-y-8">
          <.link navigate={~p"/"} class="flex items-center gap-2.5">
            <img src={~p"/images/logo.svg"} alt="" class="h-7 w-auto" />
            <span class="text-xl font-bold">Courier</span>
          </.link>

          {render_slot(@inner_block)}
        </div>
      </div>

      <div class="relative hidden overflow-hidden bg-base-200 lg:block" aria-hidden="true">
        <picture>
          <source
            type="image/webp"
            srcset={"#{~p"/images/courier-1100.webp"} 1100w, #{~p"/images/courier-1600.webp"} 1600w"}
            sizes="70vw"
          />
          <img
            src={~p"/images/courier-1600.jpg"}
            srcset={"#{~p"/images/courier-1100.jpg"} 1100w, #{~p"/images/courier-1600.jpg"} 1600w"}
            sizes="70vw"
            alt=""
            class="absolute inset-0 size-full object-cover"
          />
        </picture>

        <div class="absolute inset-0 hidden bg-base-100/40 [[data-theme=dark]_&]:block"></div>
      </div>
    </div>

    <CourierWeb.Layouts.flash_group flash={@flash} />
    """
  end

  def portal_button(assigns) do
    assigns = assign(assigns, :configured, Courier.Connectors.Portal.configured?())

    ~H"""
    <a :if={@configured} href={~p"/auth/portal"} class="btn btn-primary w-full">
      Entrar pelo portal da Setbox
    </a>
    <p
      :if={!@configured}
      id="portal-unavailable"
      class="rounded-box border border-error/30 bg-error/10 p-4 text-sm text-error"
    >
      A entrada pelo portal não está configurada. Defina PORTAL_PUBLIC_KEY.
    </p>
    """
  end
end
