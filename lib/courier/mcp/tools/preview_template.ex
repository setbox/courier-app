defmodule Courier.MCP.Tools.PreviewTemplate do
  @moduledoc """
  Renderiza um template de mensagem com as variáveis informadas (ou as de exemplo) e devolve assunto, HTML e texto, sem enviar nada.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"readOnlyHint" => true}

  alias Courier.Core.Templates
  alias Courier.MCP

  schema do
    field :template_id, :string, required: true
    field :variables, :string, description: "Objeto JSON com as variáveis; padrão: as de exemplo"
  end

  @impl true
  def execute(params, frame) do
    MCP.with_user(frame, fn _user ->
      with %{} = template <- Templates.get_template(MCP.arg(params, :template_id)),
           {:ok, variables} <- variables(MCP.arg(params, :variables)),
           {:ok, rendered} <- Templates.preview(template, variables) do
        MCP.reply(frame, %{
          assunto: rendered.subject,
          html: rendered.html_body,
          texto: rendered.text_body
        })
      else
        nil -> MCP.error(frame, "Template não encontrado.")
        {:error, reason} -> MCP.error(frame, MCP.error_text(reason))
      end
    end)
  end

  defp variables(nil), do: {:ok, nil}

  defp variables(json) do
    case Jason.decode(json) do
      {:ok, %{} = map} -> {:ok, map}
      _ -> {:error, "variables deve ser um objeto JSON."}
    end
  end
end
