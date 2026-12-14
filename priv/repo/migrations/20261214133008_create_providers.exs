defmodule Courier.Repo.Migrations.CreateProviders do
  use Ecto.Migration

  def up do
    create table(:providers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :adapter, :string, null: false
      add :description, :text, null: false
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create unique_index(:providers, [:adapter])

    execute("""
    INSERT INTO providers (id, adapter, description, active, inserted_at, updated_at) VALUES
      (gen_random_uuid(), 'postmark', 'E-mail transacional com eventos de entrega, bounce, spam, abertura e clique.', true, now(), now()),
      (gen_random_uuid(), 'brevo', 'E-mail transacional com eventos de entrega, bounce, spam, abertura e clique; rastreio ligado na conta do Brevo.', true, now(), now()),
      (gen_random_uuid(), 'sandbox', 'Para testes: o Courier guarda o e-mail e não envia; o conteúdo fica na tela de E-mails.', true, now(), now())
    """)
  end

  def down do
    drop table(:providers)
  end
end
