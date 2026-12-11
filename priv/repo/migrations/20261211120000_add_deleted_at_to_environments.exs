defmodule Courier.Repo.Migrations.AddDeletedAtToEnvironments do
  use Ecto.Migration

  def up do
    alter table(:environments) do
      add :deleted_at, :utc_datetime
    end

    drop unique_index(:environments, [:app_id, :slug])
    create unique_index(:environments, [:app_id, :slug], where: "deleted_at IS NULL")
  end

  def down do
    drop unique_index(:environments, [:app_id, :slug])
    create unique_index(:environments, [:app_id, :slug])

    alter table(:environments) do
      remove :deleted_at
    end
  end
end
