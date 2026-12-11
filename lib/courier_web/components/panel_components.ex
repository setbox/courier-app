defmodule CourierWeb.PanelComponents do
  use Phoenix.Component

  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def card(assigns) do
    ~H"""
    <section
      class={["overflow-hidden rounded-box border border-base-300 bg-base-100", @class]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </section>
    """
  end

  attr :title, :string, required: true
  attr :class, :any, default: nil
  slot :subtitle
  slot :inner_block, required: true

  def card_section(assigns) do
    ~H"""
    <.card class={["space-y-4 p-4", @class]}>
      <div class="space-y-1">
        <h2 class="text-base font-semibold">{@title}</h2>
        <p :if={@subtitle != []} class="text-sm text-base-content/70">{render_slot(@subtitle)}</p>
      </div>
      {render_slot(@inner_block)}
    </.card>
    """
  end

  attr :navigate, :string, required: true
  slot :inner_block, required: true

  def back_link(assigns) do
    ~H"""
    <.link
      navigate={@navigate}
      class="flex w-fit items-center gap-1 text-sm font-semibold text-base-content/70 hover:text-base-content"
    >
      <CourierWeb.CoreComponents.icon name="ti-chevron-left" class="size-4" />
      {render_slot(@inner_block)}
    </.link>
    """
  end

  attr :title, :string, required: true
  attr :icon, :string, default: "ti-inbox"
  slot :inner_block

  def empty_state(assigns) do
    ~H"""
    <div class="grade flex flex-col items-center justify-center gap-3 rounded-box border border-base-300/60 px-6 py-12 text-center">
      <CourierWeb.CoreComponents.icon name={@icon} class="size-8 text-base-content/40" />
      <p class="text-sm font-semibold">{@title}</p>
      <p :if={@inner_block != []} class="text-sm text-base-content/70">
        {render_slot(@inner_block)}
      </p>
    </div>
    """
  end

  attr :estado, :atom, values: [:ok, :atencao, :erro, :info, :neutro], required: true
  attr :rest, :global
  slot :inner_block, required: true

  def pilula(assigns) do
    ~H"""
    <span class={["pilula", "pilula-#{@estado}"]} {@rest}>
      {render_slot(@inner_block)}
    </span>
    """
  end

  attr :class, :string, default: "h-6 w-5"

  def simbolo(assigns) do
    ~H"""
    <svg viewBox="0 0 326 380" aria-hidden="true" class={["shrink-0", @class]}>
      <path d="M163 0L326 95L163 190L0 95Z" fill="#FB0D1C" />
      <path d="M0 160L163 252L163 380L0 285Z" fill="#E10C19" />
      <path d="M163 252L326 160L326 285L163 380Z" fill="#AF0914" />
    </svg>
    """
  end

  attr :class, :any, default: nil
  attr :rest, :global
  slot :destrutiva
  slot :inner_block

  def acoes(assigns) do
    ~H"""
    <div
      class={[
        "flex flex-wrap items-center justify-between gap-3 border-t border-base-300 pt-4",
        @class
      ]}
      {@rest}
    >
      <div class="flex flex-wrap items-center gap-2">{render_slot(@destrutiva)}</div>
      <div class="flex flex-wrap items-center gap-2">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  attr :label, :string, required: true

  slot :item, required: true do
    attr :patch, :string, required: true
    attr :active, :boolean
  end

  def segmentos(assigns) do
    ~H"""
    <div
      role="group"
      aria-label={@label}
      class="flex w-fit gap-0.5 rounded-field border border-base-300 bg-base-100 p-0.5"
    >
      <.link
        :for={item <- @item}
        patch={item.patch}
        aria-current={item[:active] && "true"}
        class={[
          "flex h-7 items-center rounded-selector px-3 text-sm",
          (item[:active] && "bg-accent/12 font-bold") ||
            "font-semibold text-neutral hover:bg-base-200"
        ]}
      >
        {render_slot(item)}
      </.link>
    </div>
    """
  end

  attr :label, :string, required: true

  slot :item, required: true do
    attr :patch, :string
    attr :navigate, :string
    attr :active, :boolean
    attr :id, :string
  end

  def abas(assigns) do
    ~H"""
    <nav
      aria-label={@label}
      class="flex gap-1 overflow-x-auto overflow-y-hidden border-b border-base-300"
    >
      <.link
        :for={item <- @item}
        id={item[:id]}
        patch={item[:patch]}
        navigate={item[:navigate]}
        aria-current={item[:active] && "page"}
        class={[
          "-mb-px flex min-h-11 items-center border-b-2 px-4 text-sm whitespace-nowrap",
          (item[:active] && "border-accent font-bold") ||
            "border-transparent font-semibold text-neutral hover:text-base-content"
        ]}
      >
        {render_slot(item)}
      </.link>
    </nav>
    """
  end

  slot :item, required: true do
    attr :navigate, :string
    attr :active, :boolean
    attr :icon, :string
    attr :grupo, :string
  end

  def nav_lateral(assigns) do
    ~H"""
    <nav class="flex gap-1 overflow-x-auto md:flex-col md:overflow-visible" aria-label="Seções">
      <div :for={{item, i} <- Enum.with_index(@item)} class="contents">
        <span
          :if={abre_grupo?(@item, item, i)}
          class={["rotulo hidden px-3 md:block", i > 0 && "md:mt-4"]}
        >
          {item[:grupo]}
        </span>
        <.link
          navigate={item[:navigate]}
          aria-current={item[:active] && "page"}
          class={[
            "flex items-center gap-2 whitespace-nowrap rounded-field px-3 py-2 text-sm",
            (item[:active] && "bg-accent/12 font-bold") ||
              "font-semibold text-base-content/70 hover:bg-base-200"
          ]}
        >
          <CourierWeb.CoreComponents.icon
            :if={item[:icon]}
            name={item[:icon]}
            class="size-4 shrink-0"
          />
          {render_slot(item)}
        </.link>
      </div>
    </nav>
    """
  end

  defp abre_grupo?(_itens, item, 0), do: !!item[:grupo]

  defp abre_grupo?(itens, item, i),
    do: !!item[:grupo] and item[:grupo] != Enum.at(itens, i - 1)[:grupo]
end
