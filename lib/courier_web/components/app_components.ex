defmodule CourierWeb.AppComponents do
  use CourierWeb, :html

  attr :app, :map, required: true
  attr :aba, :atom, values: [:environments, :emails, :failures, :templates, :providers]
  slot :novo

  def app_header(assigns) do
    ~H"""
    <.header>
      {@app.name}
      <:subtitle>Identificador <code>{@app.slug}</code></:subtitle>
      <:novo :if={@novo != []}>{render_slot(@novo)}</:novo>
    </.header>

    <.abas label="Seções da aplicação">
      <:item
        :for={{key, label, path} <- sections(@app)}
        id={"app-tab-#{key}"}
        navigate={path}
        active={key == @aba}
      >
        {label}
      </:item>
    </.abas>
    """
  end

  defp sections(app) do
    [
      {:environments, "Ambientes", ~p"/apps/#{app}"},
      {:emails, "E-mails", ~p"/apps/#{app}/emails"},
      {:failures, "Falhas", ~p"/apps/#{app}/falhas"},
      {:templates, "Templates", ~p"/apps/#{app}/templates"},
      {:providers, "Providers", ~p"/apps/#{app}/providers"}
    ]
  end
end
