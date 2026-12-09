defmodule Courier.Core.Emails.Email do
  use Ecto.Schema

  alias Courier.Core.Apps.Environment
  alias Courier.Core.Emails.{Event, Recipient}
  alias Courier.Core.Templates.Template

  @statuses [:queued, :sent, :failed]
  @categories [:transactional, :marketing]

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "emails" do
    field :status, Ecto.Enum, values: @statuses, default: :queued
    field :category, Ecto.Enum, values: @categories
    field :provider, Ecto.Enum, values: Courier.Core.Apps.ChannelConfig.providers()
    field :from, :string
    field :subject, :string
    field :reply_to, :string
    field :tag, :string
    field :message_stream, :string
    field :metadata, :map, default: %{}
    field :idempotency_key, :string
    field :track_opens, :boolean, default: false
    field :track_links, :boolean, default: false
    field :body_key, :string
    field :provider_message_id, :string
    field :error_code, :integer
    field :error_message, :string
    field :attempts, :integer, default: 0
    field :sent_at, :utc_datetime
    field :failed_at, :utc_datetime
    field :template_version, :integer

    belongs_to :environment, Environment
    belongs_to :template, Template
    has_many :recipients, Recipient, preload_order: [asc: :kind, asc: :address]
    has_many :events, Event, preload_order: [asc: :occurred_at, asc: :inserted_at]

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses
  def categories, do: @categories
end
