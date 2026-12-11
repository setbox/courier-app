defmodule Courier.Core.Apps.ChannelConfig do
  use Ecto.Schema
  import Ecto.Changeset

  alias Courier.Core.Apps.Environment

  @channels [:email]
  @providers [:postmark, :brevo, :sandbox]
  @marketing_stream "broadcast"

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id
  schema "channel_configs" do
    field :channel, Ecto.Enum, values: @channels
    field :provider, Ecto.Enum, values: @providers
    field :active, :boolean, default: false
    field :server_token, Courier.Encrypted.Binary, redact: true
    field :server_token_hint, :string
    field :from_email, :string
    field :from_name, :string
    field :message_stream, :string, default: "outbound"
    field :track_opens, :boolean, default: false
    field :track_links, :boolean, default: false
    field :inbound_password, Courier.Encrypted.Binary, redact: true
    field :postmark_webhook_id, :integer
    field :postmark_webhook_error, :string
    field :postmark_marketing_webhook_id, :integer
    field :postmark_marketing_webhook_error, :string
    field :brevo_webhook_id, :integer
    field :brevo_webhook_error, :string

    belongs_to :environment, Environment

    timestamps(type: :utc_datetime)
  end

  def providers, do: @providers

  def marketing_stream, do: @marketing_stream

  def provider_label(:postmark), do: "Postmark"
  def provider_label(:brevo), do: "Brevo"
  def provider_label(:sandbox), do: "Sandbox do Courier"

  def provider_description(:postmark),
    do: "E-mail transacional com eventos de entrega, bounce, spam, abertura e clique."

  def provider_description(:brevo),
    do:
      "E-mail transacional com eventos de entrega, bounce, spam, abertura e clique; rastreio ligado na conta do Brevo."

  def provider_description(:sandbox),
    do: "Para testes: o Courier guarda o e-mail e não envia; o conteúdo fica na tela de E-mails."

  def webhook_error(%__MODULE__{provider: :postmark, postmark_webhook_error: error})
      when is_binary(error),
      do: error

  def webhook_error(%__MODULE__{provider: :postmark, postmark_marketing_webhook_error: error})
      when is_binary(error),
      do: "Marketing (stream #{@marketing_stream}): #{error}"

  def webhook_error(%__MODULE__{provider: :brevo, brevo_webhook_error: error}), do: error
  def webhook_error(%__MODULE__{}), do: nil

  def webhook_id(%__MODULE__{provider: :postmark, postmark_webhook_id: id}), do: id
  def webhook_id(%__MODULE__{provider: :brevo, brevo_webhook_id: id}), do: id
  def webhook_id(%__MODULE__{}), do: nil

  def webhook_removal_notice(configs, result) do
    case Enum.filter(configs, &receives_events?/1) do
      [] ->
        nil

      configs ->
        places =
          Enum.map_join(configs, " e ", fn config ->
            "no #{provider_label(config.provider)} (/webhooks/#{config.provider}/#{config.environment_id})"
          end)

        "Remova o webhook deste ambiente #{places}#{removal_moment(result)}."
    end
  end

  defp removal_moment(:removed), do: ""
  defp removal_moment(:soft_deleted), do: ", depois da entrega dos últimos e-mails"

  def receives_events?(%__MODULE__{provider: provider}), do: provider in [:postmark, :brevo]

  def email_changeset(config, attrs) do
    config
    |> cast(attrs, [
      :provider,
      :from_email,
      :from_name,
      :message_stream,
      :track_opens,
      :track_links
    ])
    |> put_server_token(attrs)
    |> put_change(:channel, :email)
    |> put_default_provider()
    |> update_change(:from_email, &String.trim/1)
    |> update_change(:from_name, &String.trim/1)
    |> validate_server_token()
    |> validate_required([:from_email], message: "não pode ficar em branco")
    |> validate_format(:from_email, ~r/^[^@,;\s]+@[^@,;\s]+$/,
      message: "precisa ter o @ e não pode ter espaços"
    )
    |> validate_length(:from_name, max: 120, message: "deve ter no máximo 120 caracteres")
    |> validate_provider_fields()
    |> unique_constraint([:environment_id, :channel, :provider])
    |> ensure_inbound_password()
  end

  def ready?(%__MODULE__{provider: :sandbox, from_email: from}),
    do: is_binary(from) and from != ""

  def ready?(%__MODULE__{provider: provider} = config) when provider in [:postmark, :brevo],
    do: credentials_present?(config)

  def ready?(_config), do: false

  defp credentials_present?(%__MODULE__{server_token: token, from_email: from}),
    do: is_binary(token) and token != "" and is_binary(from) and from != ""

  def new_inbound_password do
    :crypto.strong_rand_bytes(24) |> Base.url_encode64(padding: false)
  end

  defp put_server_token(changeset, attrs) do
    token = attrs["server_token"] || attrs[:server_token]

    case is_binary(token) && String.trim(token) do
      value when is_binary(value) and value != "" ->
        changeset
        |> put_change(:server_token, value)
        |> put_change(:server_token_hint, String.slice(value, -4, 4))

      _ ->
        changeset
    end
  end

  defp put_default_provider(changeset) do
    if get_field(changeset, :provider),
      do: changeset,
      else: put_change(changeset, :provider, :postmark)
  end

  defp validate_server_token(changeset) do
    case get_field(changeset, :provider) do
      :sandbox -> change(changeset, server_token: nil, server_token_hint: nil)
      provider -> validate_provider_token(changeset, provider)
    end
  end

  defp validate_provider_token(changeset, provider) do
    validate_required(changeset, [:server_token], message: token_message(provider))
  end

  defp token_message(:brevo), do: "informe a API Key do Brevo"
  defp token_message(_provider), do: "informe o Server API Token do Postmark"

  defp validate_provider_fields(changeset) do
    case get_field(changeset, :provider) do
      :postmark ->
        validate_required(changeset, [:message_stream], message: "não pode ficar em branco")

      _ ->
        changeset
    end
  end

  defp ensure_inbound_password(changeset) do
    if get_field(changeset, :inbound_password) do
      changeset
    else
      put_change(changeset, :inbound_password, new_inbound_password())
    end
  end
end
