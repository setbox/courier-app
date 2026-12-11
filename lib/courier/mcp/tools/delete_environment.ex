defmodule Courier.MCP.Tools.DeleteEnvironment do
  @moduledoc """
  Exclui um ambiente de uma aplicação. O token deixa de valer na hora e não há como desfazer. Sem nenhum envio, o ambiente é apagado com as configurações (resultado `removido`); se já houve envio, ele some das telas e das listas, mas o histórico e as contagens continuam (resultado `excluido_com_historico`) e os e-mails que já estão na fila ainda são enviados. Quando o resultado traz `aviso`, repasse à pessoa: o webhook precisa ser removido no provider. Pede confirmação à pessoa, com o motivo. Sem formulário, pergunte o motivo e se ela confirma, e chame com `reason` e `confirm: true`.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"destructiveHint" => true}

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig
  alias Courier.MCP
  alias Courier.MCP.Data

  schema do
    field :environment_id, :string, required: true
    field :reason, :string, description: "Motivo dado pela pessoa (sem formulário)"
    field :confirm, :boolean, description: "true depois que a pessoa confirmou (sem formulário)"
  end

  @impl true
  def execute(params, frame) do
    MCP.with_user(frame, fn user ->
      case Apps.get_environment(MCP.arg(params, :environment_id)) do
        nil ->
          MCP.error(frame, "Ambiente não encontrado.")

        env ->
          MCP.write(frame, user, params, %{
            tool: "delete_environment",
            message:
              "EXCLUIR o ambiente #{Data.environment_label(env)}; o token deixa de valer, os e-mails que já estão na fila ainda serão enviados e não há como desfazer",
            run: fn -> delete(env) end
          })
      end
    end)
  end

  defp delete(env) do
    configs = Apps.list_email_configs(env)

    env
    |> Apps.delete_environment()
    |> MCP.ok(fn result ->
      MCP.present(%{
        resultado: result(result),
        aviso: ChannelConfig.webhook_removal_notice(configs, result)
      })
    end)
  end

  defp result(:removed), do: "removido"
  defp result(:soft_deleted), do: "excluido_com_historico"
end
