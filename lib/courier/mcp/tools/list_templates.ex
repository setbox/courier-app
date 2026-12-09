defmodule Courier.MCP.Tools.ListTemplates do
  @moduledoc """
  Templates de e-mail guardados no Courier (mensagens, layouts e partials), de todas as aplicações ou de uma.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Courier.Core.Templates
  alias Courier.MCP
  alias Courier.MCP.Data

  schema do
    field :app_id, :string, description: "Só os templates desta aplicação"
  end

  @impl true
  def execute(params, frame) do
    MCP.with_user(frame, fn _user ->
      templates = Templates.list_templates(app_id: MCP.arg(params, :app_id))
      MCP.reply(frame, %{templates: Enum.map(templates, &Data.template_row/1)})
    end)
  end
end
