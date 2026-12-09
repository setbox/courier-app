defmodule Courier.Core.Templates.Template do
  use Ecto.Schema
  import Ecto.Changeset

  alias Courier.Core.Apps.App
  alias Courier.Core.Templates.{Renderer, Version}

  @kinds [:message, :layout, :partial]
  @code ~r/^[a-z][a-z0-9_]*$/
  @max_sample_bytes 65_536

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "email_templates" do
    field :code, :string
    field :kind, Ecto.Enum, values: @kinds, default: :message
    field :description, :string
    field :subject, :string
    field :html, :string
    field :text, :string
    field :sample_variables, :map, default: %{}
    field :version, :integer, default: 1

    belongs_to :app, App
    belongs_to :layout, __MODULE__
    has_many :versions, Version, preload_order: [desc: :version]

    timestamps(type: :utc_datetime)
  end

  def kinds, do: @kinds

  def content_fields, do: [:subject, :html, :text]

  def changeset(template, attrs) do
    template
    |> cast(attrs, [:code, :kind, :description, :layout_id, :subject, :html, :text])
    |> cast_sample_variables(attrs)
    |> update_change(:code, &String.trim/1)
    |> validate_required([:code], message: "não pode ficar em branco")
    |> validate_format(:code, @code,
      message: "use letras minúsculas, números e _, começando por letra"
    )
    |> validate_length(:code, max: 80, message: "deve ter no máximo 80 caracteres")
    |> validate_length(:description, max: 200, message: "deve ter no máximo 200 caracteres")
    |> validate_by_kind()
    |> validate_liquid(:subject)
    |> validate_liquid(:html)
    |> validate_liquid(:text)
    |> unique_constraint([:app_id, :code], message: "já existe nesta aplicação")
  end

  defp cast_sample_variables(changeset, attrs) do
    case attrs["sample_variables"] || attrs[:sample_variables] do
      nil -> changeset
      "" -> put_change(changeset, :sample_variables, %{})
      json when is_binary(json) -> put_sample_json(changeset, json)
      %{} = map -> put_change(changeset, :sample_variables, map)
      _other -> add_error(changeset, :sample_variables, "deve ser um objeto JSON")
    end
    |> validate_change(:sample_variables, fn :sample_variables, value ->
      if byte_size(Jason.encode!(value)) > @max_sample_bytes,
        do: [sample_variables: "deve ter no máximo 64 KB"],
        else: []
    end)
  end

  defp put_sample_json(changeset, json) do
    case Jason.decode(json) do
      {:ok, %{} = map} -> put_change(changeset, :sample_variables, map)
      _ -> add_error(changeset, :sample_variables, "deve ser um objeto JSON")
    end
  end

  defp validate_by_kind(changeset) do
    case get_field(changeset, :kind) do
      :message ->
        changeset
        |> validate_required([:subject], message: "não pode ficar em branco")
        |> validate_some_body()

      :layout ->
        changeset
        |> put_change(:subject, nil)
        |> put_change(:layout_id, nil)
        |> validate_some_body()

      :partial ->
        changeset
        |> put_change(:subject, nil)
        |> put_change(:layout_id, nil)
        |> validate_some_body()
    end
  end

  defp validate_some_body(changeset) do
    if blank?(get_field(changeset, :html)) and blank?(get_field(changeset, :text)),
      do: add_error(changeset, :html, "preencha o HTML ou o texto"),
      else: changeset
  end

  defp validate_liquid(changeset, field) do
    validate_change(changeset, field, fn ^field, source ->
      case Renderer.parse(source) do
        {:ok, _parsed} -> []
        {:error, message} -> [{field, "Liquid inválido: #{message}"}]
      end
    end)
  end

  defp blank?(value), do: is_nil(value) or String.trim(value) == ""
end
