defmodule Courier.MCP.Tools.PutTemplates do
  @moduledoc """
  Cria ou atualiza, numa só operação, templates de e-mail de uma aplicação, identificados pelo código. Conteúdo em Liquid; mensagem usa `layout` (código de um layout) e `{% render 'partial', ... %}`. Conteúdo alterado ganha versão nova. Grave primeiro partials e layouts, ou mande tudo na mesma lista nessa ordem. Pede confirmação à pessoa, com o motivo. Sem formulário, pergunte o motivo e se ela confirma, e chame com `reason` e `confirm: true`.
  """

  use Anubis.Server.Component, type: :tool, annotations: %{"destructiveHint" => true}

  alias Courier.Core.{Apps, Templates}
  alias Courier.MCP
  alias Courier.MCP.Data

  schema do
    field :app_id, :string, required: true

    embeds_many :templates, required: true do
      field :code, :string, required: true
      field :kind, :string, description: "message (padrão), layout ou partial"
      field :layout, :string, description: "Código do layout (só mensagem)"
      field :description, :string
      field :subject, :string, description: "Assunto em Liquid (só mensagem)"
      field :html, :string
      field :text, :string

      field :sample_variables, :string,
        description: "Objeto JSON de exemplo para a pré-visualização"
    end

    field :reason, :string, description: "Motivo dado pela pessoa (sem formulário)"
    field :confirm, :boolean, description: "true depois que a pessoa confirmou (sem formulário)"
  end

  @impl true
  def execute(params, frame) do
    MCP.with_user(frame, fn user ->
      app = Apps.get_app!(MCP.arg(params, :app_id))
      templates = MCP.arg(params, :templates)
      codes = Enum.map_join(templates, ", ", &value(&1, :code))

      MCP.write(frame, user, params, %{
        tool: "put_templates",
        message: "GRAVAR #{length(templates)} template(s) em #{app.name}: #{codes}",
        run: fn ->
          app
          |> Templates.put_templates(Enum.map(templates, &attrs/1), user)
          |> MCP.ok(&%{templates: Enum.map(&1, fn template -> Data.template_row(template) end)})
        end
      })
    end)
  end

  defp attrs(template) do
    %{
      "code" => value(template, :code),
      "kind" => value(template, :kind) || "message",
      "layout" => value(template, :layout),
      "description" => value(template, :description),
      "subject" => value(template, :subject),
      "html" => value(template, :html),
      "text" => value(template, :text),
      "sample_variables" => value(template, :sample_variables)
    }
    |> MCP.present()
  end

  defp value(map, key), do: Map.get(map, key) || Map.get(map, Atom.to_string(key))
end
