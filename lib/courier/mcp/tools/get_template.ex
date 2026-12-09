defmodule Courier.MCP.Tools.GetTemplate do
  @moduledoc """
  Um template de e-mail com o conteúdo Liquid (assunto, HTML e texto), o layout e as variáveis de exemplo.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Courier.Core.Templates
  alias Courier.MCP
  alias Courier.MCP.Data

  schema do
    field :template_id, :string, required: true
  end

  @impl true
  def execute(params, frame) do
    MCP.with_user(frame, fn _user ->
      case Templates.get_template(MCP.arg(params, :template_id)) do
        nil -> MCP.error(frame, "Template não encontrado.")
        template -> MCP.reply(frame, Data.template(template))
      end
    end)
  end
end
