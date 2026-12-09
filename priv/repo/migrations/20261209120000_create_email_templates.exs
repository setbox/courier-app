defmodule Courier.Repo.Migrations.CreateEmailTemplates do
  use Ecto.Migration

  def change do
    create table(:email_templates, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :app_id, references(:apps, type: :binary_id, on_delete: :delete_all), null: false
      add :code, :string, null: false
      add :kind, :string, null: false
      add :description, :string
      add :layout_id, references(:email_templates, type: :binary_id, on_delete: :nilify_all)
      add :subject, :text
      add :html, :text
      add :text, :text
      add :sample_variables, :map, null: false, default: %{}
      add :version, :integer, null: false, default: 1

      timestamps(type: :utc_datetime)
    end

    create unique_index(:email_templates, [:app_id, :code])

    create table(:email_template_versions, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :template_id, references(:email_templates, type: :binary_id, on_delete: :delete_all),
        null: false

      add :version, :integer, null: false
      add :subject, :text
      add :html, :text
      add :text, :text
      add :user_id, references(:users, type: :binary_id, on_delete: :nilify_all)

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create unique_index(:email_template_versions, [:template_id, :version])

    alter table(:emails) do
      add :template_id, references(:email_templates, type: :binary_id, on_delete: :nilify_all)
      add :template_version, :integer
    end
  end
end
