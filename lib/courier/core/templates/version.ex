defmodule Courier.Core.Templates.Version do
  use Ecto.Schema

  alias Courier.Core.Accounts.User
  alias Courier.Core.Templates.Template

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "email_template_versions" do
    field :version, :integer
    field :subject, :string
    field :html, :string
    field :text, :string

    belongs_to :template, Template
    belongs_to :user, User

    timestamps(type: :utc_datetime, updated_at: false)
  end
end
