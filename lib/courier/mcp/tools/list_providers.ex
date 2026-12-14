defmodule Courier.MCP.Tools.ListProviders do
  @moduledoc """
  Providers de e-mail cadastrados no Courier (postmark, brevo, sandbox), se estão ativos e os ambientes que usam cada um. Provider inativo não pode ser adicionado a novos ambientes; quem já usa continua enviando.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig
  alias Courier.MCP
  alias Courier.MCP.Data

  schema do
  end

  @impl true
  def execute(_params, frame) do
    MCP.with_user(frame, fn _user ->
      providers =
        Enum.map(Apps.list_providers(), fn provider ->
          %{
            provider: provider.adapter,
            nome: ChannelConfig.provider_label(provider.adapter),
            descricao: provider.description,
            ativo: provider.active,
            ambientes:
              Enum.map(
                Apps.list_environments_using(provider.adapter),
                &%{id: &1.id, nome: Data.environment_label(&1)}
              )
          }
        end)

      MCP.reply(frame, %{providers: providers})
    end)
  end
end
