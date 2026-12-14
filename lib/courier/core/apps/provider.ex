defmodule Courier.Core.Apps.Provider do
  use Ecto.Schema
  import Ecto.Changeset

  alias Courier.Core.Apps.ChannelConfig

  @primary_key {:id, :binary_id, autogenerate: true}
  schema "providers" do
    field :adapter, Ecto.Enum, values: ChannelConfig.providers()
    field :description, :string
    field :active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  def create_changeset(provider, attrs) do
    provider
    |> cast(attrs, [:adapter, :description])
    |> validate_required([:adapter, :description], message: "não pode ficar em branco")
    |> unique_constraint(:adapter, message: "já está cadastrado")
  end

  def changeset(provider, attrs) do
    provider
    |> cast(attrs, [:description])
    |> validate_required([:description], message: "não pode ficar em branco")
  end
end
