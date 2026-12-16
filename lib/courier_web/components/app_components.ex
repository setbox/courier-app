defmodule CourierWeb.AppComponents do
  use CourierWeb, :html

  attr :app, :map, required: true
  attr :aba, :atom, values: [:dashboard, :environments, :templates]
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
      {:dashboard, "Painel", ~p"/apps/#{app}"},
      {:environments, "Ambientes", ~p"/apps/#{app}/environments"},
      {:templates, "Templates", ~p"/apps/#{app}/templates"}
    ]
  end

  attr :environment, :map, required: true
  attr :aba, :atom, values: [:emails, :failures, :providers, :recipients, :settings]

  def environment_header(assigns) do
    ~H"""
    <.back_link navigate={~p"/apps/#{@environment.app}/environments"}>
      {@environment.app.name}
    </.back_link>

    <.header>
      {@environment.name}
      <:subtitle>
        Ambiente <code>{@environment.slug}</code> de {@environment.app.name}
      </:subtitle>
      <:novo>
        <.button navigate={~p"/apps/#{@environment.app}/environments/#{@environment}/edit"}>
          Editar
        </.button>
      </:novo>
    </.header>

    <.abas label="Seções do ambiente">
      <:item
        :for={{key, label, path} <- environment_sections(@environment)}
        id={"tab-#{key}"}
        patch={if(same_view?(key, @aba), do: path)}
        navigate={if(!same_view?(key, @aba), do: path)}
        active={key == @aba}
      >
        {label}
      </:item>
    </.abas>
    """
  end

  @detail_tabs [:providers, :recipients, :settings]

  defp same_view?(key, aba), do: key in @detail_tabs and aba in @detail_tabs

  defp environment_sections(%{app: app} = environment) do
    [
      {:emails, "E-mails", ~p"/apps/#{app}/environments/#{environment}/emails"},
      {:failures, "Falhas", ~p"/apps/#{app}/environments/#{environment}/falhas"},
      {:providers, "Providers", ~p"/apps/#{app}/environments/#{environment}"},
      {:recipients, "Destinatários",
       ~p"/apps/#{app}/environments/#{environment}?aba=destinatarios"},
      {:settings, "Configurações", ~p"/apps/#{app}/environments/#{environment}?aba=configuracoes"}
    ]
  end
end
