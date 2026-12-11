defmodule Courier.Core.Templates do
  import Ecto.Query, warn: false

  alias Courier.Core.Accounts.User
  alias Courier.Core.Apps.App
  alias Courier.Core.Templates.{Renderer, Template, Version}
  alias Courier.Repo

  def list_templates(filters \\ []) do
    Template
    |> filter(filters)
    |> join(:inner, [t], a in assoc(t, :app), as: :app)
    |> order_by([t, app: a], asc: a.name, asc: t.kind, asc: t.code)
    |> preload([app: a], app: a)
    |> Repo.all()
  end

  defp filter(query, filters) do
    Enum.reduce(filters, query, fn
      {_key, value}, query when value in [nil, ""] -> query
      {:app_id, id}, query -> where(query, [t], t.app_id == ^id)
      {:kind, kind}, query -> where(query, [t], t.kind == ^kind)
      _other, query -> query
    end)
  end

  def list_layouts(app_id) do
    Repo.all(
      from t in Template,
        where: t.app_id == ^app_id and t.kind == :layout,
        order_by: [asc: t.code]
    )
  end

  def get_template!(id), do: Template |> Repo.get!(id) |> preload_template()

  def get_app_template!(app_id, id) do
    Template
    |> where([t], t.app_id == ^app_id)
    |> Repo.get!(id)
    |> preload_template()
  end

  defp preload_template(template) do
    Repo.preload(template, [:app, :layout, versions: [:user]])
  end

  def get_template(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Template |> Repo.get(uuid) |> Repo.preload([:app, :layout])
      :error -> nil
    end
  end

  def get_template_by_code(app_id, code) when is_binary(code) do
    Template
    |> Repo.get_by(app_id: app_id, code: code)
    |> Repo.preload(:layout)
  end

  def change_template(%Template{} = template, attrs \\ %{}),
    do: Template.changeset(template, attrs)

  def create_template(%App{} = app, attrs, user \\ nil) do
    Repo.transact(fn ->
      with {:ok, template} <-
             %Template{app_id: app.id}
             |> Template.changeset(attrs)
             |> validate_layout(app.id)
             |> Repo.insert() do
        insert_version!(template, user)
        {:ok, template}
      end
    end)
  end

  def update_template(%Template{} = template, attrs, user \\ nil) do
    changeset =
      template
      |> Template.changeset(attrs)
      |> validate_layout(template.app_id)

    changed? = Enum.any?(Template.content_fields(), &Map.has_key?(changeset.changes, &1))

    changeset =
      if changed?,
        do: Ecto.Changeset.put_change(changeset, :version, template.version + 1),
        else: changeset

    Repo.transact(fn ->
      with {:ok, updated} <- Repo.update(changeset) do
        if changed?, do: insert_version!(updated, user)
        {:ok, updated}
      end
    end)
  end

  def put_template(%App{} = app, %{"code" => code} = attrs, user \\ nil) when is_binary(code) do
    case get_template_by_code(app.id, String.trim(code)) do
      nil -> create_template(app, attrs, user)
      template -> update_template(template, attrs, user)
    end
  end

  def put_templates(%App{} = app, list, user \\ nil) when is_list(list) do
    Repo.transact(fn ->
      Enum.reduce_while(list, {:ok, []}, fn attrs, {:ok, saved} ->
        case put_template(app, with_layout_id(app, attrs), user) do
          {:ok, template} -> {:cont, {:ok, [template | saved]}}
          {:error, changeset} -> {:halt, {:error, describe_error(attrs, changeset)}}
        end
      end)
      |> case do
        {:ok, saved} -> {:ok, Enum.reverse(saved)}
        error -> error
      end
    end)
  end

  defp with_layout_id(app, %{"layout" => code} = attrs) when is_binary(code) do
    layout_id =
      case get_template_by_code(app.id, code) do
        %Template{kind: :layout, id: id} -> id
        _ -> Ecto.UUID.generate()
      end

    attrs |> Map.delete("layout") |> Map.put("layout_id", layout_id)
  end

  defp with_layout_id(_app, attrs), do: attrs

  defp describe_error(attrs, %Ecto.Changeset{} = changeset) do
    errors =
      changeset
      |> Ecto.Changeset.traverse_errors(fn {message, _opts} -> message end)
      |> Enum.map_join("; ", fn {field, messages} -> "#{field} #{Enum.join(messages, ", ")}" end)

    "#{attrs["code"]}: #{errors}"
  end

  def delete_template(%Template{} = template), do: Repo.delete(template)

  defp validate_layout(changeset, app_id) do
    Ecto.Changeset.validate_change(changeset, :layout_id, fn :layout_id, layout_id ->
      case Repo.get(Template, layout_id) do
        %Template{app_id: ^app_id, kind: :layout} -> []
        _ -> [layout_id: "deve ser um layout desta aplicação"]
      end
    end)
  end

  defp insert_version!(%Template{} = template, user) do
    Repo.insert!(%Version{
      template_id: template.id,
      version: template.version,
      subject: template.subject,
      html: template.html,
      text: template.text,
      user_id: user_id(user)
    })
  end

  defp user_id(%User{id: id}), do: id
  defp user_id(_user), do: nil

  def render(app_id, code, variables) when is_map(variables) do
    case get_template_by_code(app_id, code) do
      %Template{kind: :message} = template ->
        with {:ok, rendered} <- render_template(template, variables) do
          {:ok, template, rendered}
        end

      _ ->
        {:error, :unknown_template}
    end
  end

  def preview(template, variables \\ nil)

  def preview(%Template{kind: :message} = template, variables) do
    template
    |> Repo.preload(:layout)
    |> render_template(variables || template.sample_variables)
  end

  def preview(%Template{}, _variables),
    do: {:error, {:template_render_error, "Só mensagem tem pré-visualização."}}

  defp render_template(template, variables) do
    case Renderer.render(template, partials(template.app_id), variables) do
      {:ok, rendered} -> {:ok, rendered}
      {:error, message} -> {:error, {:template_render_error, message}}
    end
  end

  defp partials(app_id) do
    Repo.all(
      from t in Template,
        where: t.app_id == ^app_id and t.kind == :partial,
        select: {t.code, %{html: t.html, text: t.text}}
    )
    |> Map.new()
  end
end
