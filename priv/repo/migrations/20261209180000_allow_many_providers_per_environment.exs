defmodule Courier.Repo.Migrations.AllowManyProvidersPerEnvironment do
  use Ecto.Migration

  def up do
    alter table(:channel_configs) do
      add :active, :boolean, null: false, default: false
    end

    execute "UPDATE channel_configs SET active = true"

    drop unique_index(:channel_configs, [:environment_id, :channel])
    create unique_index(:channel_configs, [:environment_id, :channel, :provider])

    create unique_index(:channel_configs, [:environment_id, :channel],
             where: "active",
             name: :channel_configs_active_index
           )
  end

  def down do
    execute "DELETE FROM channel_configs WHERE NOT active"

    drop index(:channel_configs, [:environment_id, :channel], name: :channel_configs_active_index)
    drop unique_index(:channel_configs, [:environment_id, :channel, :provider])
    create unique_index(:channel_configs, [:environment_id, :channel])

    alter table(:channel_configs) do
      remove :active
    end
  end
end
