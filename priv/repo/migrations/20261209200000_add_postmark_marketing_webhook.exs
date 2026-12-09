defmodule Courier.Repo.Migrations.AddPostmarkMarketingWebhook do
  use Ecto.Migration

  def change do
    alter table(:channel_configs) do
      add :postmark_marketing_webhook_id, :bigint
      add :postmark_marketing_webhook_error, :text
    end
  end
end
