defmodule Courier.Core.Apps do
  import Ecto.Query, warn: false

  alias Courier.Connectors.{Brevo, Postmark}
  alias Courier.Core.Apps.{App, ChannelConfig, Environment, Provider}
  alias Courier.Core.Emails.Email
  alias Courier.Core.Stats.DailyStat
  alias Courier.Core.Tokens
  alias Courier.Core.Unsubscribes.Suppression
  alias Courier.Repo

  def list_apps do
    Repo.all(
      from a in App,
        order_by: [asc: a.name],
        preload: [environments: ^active_environments()]
    )
  end

  defp active_environments,
    do: from(e in Environment, where: is_nil(e.deleted_at), order_by: [asc: e.name])

  def list_environments,
    do: Enum.reject(list_environments_with_deleted(), &Environment.deleted?/1)

  def list_environments_with_deleted do
    Repo.all(
      from e in Environment,
        join: a in assoc(e, :app),
        order_by: [asc: a.name, asc: e.name],
        preload: [app: a]
    )
  end

  def active_providers(%App{id: app_id}) do
    Repo.all(
      from c in ChannelConfig,
        join: e in assoc(c, :environment),
        where: c.channel == :email and c.active and is_nil(e.deleted_at) and e.app_id == ^app_id,
        select: {e.id, c.provider}
    )
    |> Map.new()
  end

  def list_providers do
    Provider
    |> Repo.all()
    |> Enum.sort_by(&Enum.find_index(ChannelConfig.providers(), fn p -> p == &1.adapter end))
  end

  def get_provider!(id), do: Repo.get!(Provider, id)

  def get_provider_by_adapter(adapter), do: Repo.get_by(Provider, adapter: adapter)

  def unregistered_adapters do
    registered = Repo.all(from p in Provider, select: p.adapter)
    ChannelConfig.providers() -- registered
  end

  def change_provider(provider, attrs \\ %{})

  def change_provider(%Provider{id: nil} = provider, attrs),
    do: Provider.create_changeset(provider, attrs)

  def change_provider(%Provider{} = provider, attrs), do: Provider.changeset(provider, attrs)

  def create_provider(attrs),
    do: %Provider{} |> Provider.create_changeset(attrs) |> Repo.insert()

  def update_provider(%Provider{} = provider, attrs),
    do: provider |> Provider.changeset(attrs) |> Repo.update()

  def set_provider_active(%Provider{} = provider, active),
    do: provider |> Ecto.Changeset.change(active: active) |> Repo.update()

  def available_providers(%Environment{id: environment_id}) do
    Repo.all(
      from p in Provider,
        left_join: c in ChannelConfig,
        on:
          c.environment_id == ^environment_id and c.channel == :email and
            c.provider == p.adapter,
        where: p.active and is_nil(c.id),
        select: p.adapter
    )
    |> then(fn adapters -> Enum.filter(ChannelConfig.providers(), &(&1 in adapters)) end)
  end

  def list_environments_using(provider),
    do: Environment |> environments_using(provider) |> Repo.all()

  defp environments_using(query, provider) do
    from e in query,
      join: c in ChannelConfig,
      on: c.environment_id == e.id and c.channel == :email and c.active,
      join: a in assoc(e, :app),
      where: c.provider == ^provider and is_nil(e.deleted_at),
      order_by: [asc: a.name, asc: e.name],
      preload: [app: a]
  end

  def get_app!(id) do
    App
    |> Repo.get!(id)
    |> Repo.preload(environments: active_environments())
  end

  def change_app(%App{} = app, attrs \\ %{}), do: App.changeset(app, attrs)

  def create_app(attrs) do
    %App{}
    |> App.changeset(attrs)
    |> Repo.insert()
  end

  def update_app(%App{} = app, attrs) do
    app
    |> App.changeset(attrs)
    |> Repo.update()
  end

  def get_environment!(app_id, id) do
    Environment
    |> where([e], e.app_id == ^app_id and is_nil(e.deleted_at))
    |> Repo.get!(id)
    |> Repo.preload(:app)
  end

  def get_environment(id) do
    case get_environment_with_deleted(id) do
      %Environment{deleted_at: nil} = environment -> environment
      _ -> nil
    end
  end

  def get_environment_with_deleted(id) do
    case Ecto.UUID.cast(id) do
      {:ok, uuid} -> Environment |> Repo.get(uuid) |> Repo.preload(:app)
      :error -> nil
    end
  end

  def change_environment(%Environment{} = environment, attrs \\ %{}),
    do: Environment.changeset(environment, attrs)

  def create_environment(%App{} = app, attrs) do
    %Environment{app_id: app.id}
    |> Environment.changeset(attrs)
    |> Repo.insert()
  end

  def update_environment(%Environment{} = environment, attrs) do
    environment
    |> Environment.changeset(attrs)
    |> Repo.update()
  end

  def delete_environment(%Environment{id: id}) do
    Repo.transact(fn ->
      environment =
        Repo.one(
          from e in Environment, where: e.id == ^id and is_nil(e.deleted_at), lock: "FOR UPDATE"
        )

      cond do
        is_nil(environment) -> {:error, :not_found}
        environment_history?(id) -> soft_delete_environment(environment)
        true -> remove_environment(environment)
      end
    end)
  end

  defp environment_history?(id) do
    Enum.any?(
      [Email, DailyStat, Suppression],
      &Repo.exists?(from r in &1, where: r.environment_id == ^id)
    )
  end

  defp soft_delete_environment(environment) do
    changeset =
      Ecto.Changeset.change(environment,
        deleted_at: DateTime.utc_now(:second),
        client_token_hash: nil,
        client_token_hint: nil
      )

    with {:ok, _environment} <- Repo.update(changeset), do: {:ok, :soft_deleted}
  end

  defp remove_environment(environment) do
    with {:ok, _environment} <- Repo.delete(environment), do: {:ok, :removed}
  end

  def regenerate_client_token(%Environment{} = environment) do
    token = Tokens.generate_client_token()

    environment
    |> Ecto.Changeset.change(
      client_token_hash: Tokens.hash(token),
      client_token_hint: Tokens.hint(token),
      client_token_generated_at: DateTime.utc_now(:second)
    )
    |> Repo.update()
    |> case do
      {:ok, environment} -> {:ok, environment, token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def get_environment_by_client_token(token) do
    if Tokens.client_token?(token) do
      active_environments()
      |> Repo.get_by(client_token_hash: Tokens.hash(token))
      |> Repo.preload(:app)
    end
  end

  def change_webhook(%Environment{} = environment, attrs \\ %{}),
    do: Environment.webhook_changeset(environment, attrs)

  def update_webhook(%Environment{} = environment, attrs) do
    changeset = Environment.webhook_changeset(environment, attrs)

    {changeset, secret} =
      if Ecto.Changeset.get_field(changeset, :webhook_url) && is_nil(environment.webhook_secret) do
        secret = Tokens.generate_secret()
        {Ecto.Changeset.put_change(changeset, :webhook_secret, secret), secret}
      else
        {changeset, nil}
      end

    case Repo.update(changeset) do
      {:ok, environment} -> {:ok, environment, secret}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def change_recipient_lists(%Environment{} = environment, attrs \\ %{}),
    do: Environment.recipient_lists_changeset(environment, attrs)

  def update_recipient_lists(%Environment{} = environment, attrs) do
    environment
    |> Environment.recipient_lists_changeset(attrs)
    |> Repo.update()
  end

  def regenerate_webhook_secret(%Environment{} = environment) do
    secret = Tokens.generate_secret()

    environment
    |> Ecto.Changeset.change(webhook_secret: secret)
    |> Repo.update()
    |> case do
      {:ok, environment} -> {:ok, environment, secret}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def email_config(%Environment{id: environment_id}) do
    Repo.get_by(ChannelConfig, environment_id: environment_id, channel: :email, active: true)
  end

  def email_config(%Environment{id: environment_id}, provider) do
    Repo.get_by(ChannelConfig,
      environment_id: environment_id,
      channel: :email,
      provider: provider
    )
  end

  def list_email_configs(%Environment{id: environment_id}) do
    Repo.all(
      from c in ChannelConfig,
        where: c.environment_id == ^environment_id and c.channel == :email,
        order_by: [desc: c.active, asc: c.provider]
    )
  end

  def email_config_for_edit(%Environment{} = environment, provider) do
    email_config(environment, provider) || new_email_config(environment, provider)
  end

  defp new_email_config(environment, provider) do
    sender = email_config(environment) || %ChannelConfig{}

    %ChannelConfig{
      environment_id: environment.id,
      provider: provider,
      from_email: sender.from_email,
      from_name: sender.from_name
    }
  end

  def change_email_config(%ChannelConfig{} = config, attrs \\ %{}),
    do: ChannelConfig.email_changeset(config, attrs)

  def save_email_config(%Environment{} = environment, attrs, inbound_url) do
    active = email_config(environment)
    provider = requested_provider(attrs) || (active && active.provider) || :postmark
    config = email_config_for_edit(environment, provider)

    if config.id || provider in available_providers(environment) do
      changeset =
        config
        |> ChannelConfig.email_changeset(attrs)
        |> activate_first(active)

      with {:ok, config} <- Repo.insert_or_update(changeset) do
        {:ok, register_webhook(config, inbound_url)}
      end
    else
      {:error, :provider_inactive}
    end
  end

  def delete_email_config(%Environment{} = environment, provider) do
    case email_config(environment, provider) do
      nil -> {:error, :not_found}
      %ChannelConfig{active: true} -> {:error, :default_provider}
      config -> Repo.delete(config)
    end
  end

  defp requested_provider(attrs) do
    value = attrs["provider"] || attrs[:provider]
    Enum.find(ChannelConfig.providers(), &(to_string(&1) == to_string(value)))
  end

  defp activate_first(changeset, nil), do: Ecto.Changeset.put_change(changeset, :active, true)
  defp activate_first(changeset, _active), do: changeset

  def activate_email_provider(%Environment{id: environment_id} = environment, provider) do
    config = email_config(environment, provider)

    if ChannelConfig.ready?(config) do
      Repo.transact(fn ->
        Repo.update_all(
          from(c in ChannelConfig,
            where: c.environment_id == ^environment_id and c.channel == :email and c.active
          ),
          set: [active: false, updated_at: DateTime.utc_now(:second)]
        )

        %{config | active: false} |> Ecto.Changeset.change(active: true) |> Repo.update()
      end)
    else
      {:error, :provider_not_configured}
    end
  end

  def regenerate_inbound_password(%ChannelConfig{} = config, inbound_url) do
    config
    |> Ecto.Changeset.change(inbound_password: ChannelConfig.new_inbound_password())
    |> Repo.update!()
    |> register_webhook(inbound_url)
  end

  def register_webhook(%ChannelConfig{provider: :postmark} = config, inbound_url),
    do: register_postmark_webhook(config, inbound_url)

  def register_webhook(%ChannelConfig{provider: :brevo} = config, inbound_url),
    do: register_brevo_webhook(config, inbound_url)

  def register_webhook(%ChannelConfig{} = config, _inbound_url), do: config

  def register_webhooks(provider, inbound_url) when is_function(inbound_url, 1) do
    from(c in ChannelConfig,
      join: e in assoc(c, :environment),
      join: a in assoc(e, :app),
      where: c.channel == :email and c.provider == ^provider and is_nil(e.deleted_at),
      order_by: [asc: a.name, asc: e.name],
      preload: [environment: {e, app: a}]
    )
    |> Repo.all()
    |> Enum.map(&register_webhook(&1, inbound_url.(&1.environment)))
  end

  def inbound_username, do: "courier"

  def register_postmark_webhook(%ChannelConfig{} = config, inbound_url) do
    changes =
      postmark_webhook(config, inbound_url, config.message_stream, config.postmark_webhook_id)

    marketing = marketing_webhook(config, inbound_url)

    config
    |> Ecto.Changeset.change(
      postmark_webhook_id: changes.id,
      postmark_webhook_error: changes.error,
      postmark_marketing_webhook_id: marketing.id,
      postmark_marketing_webhook_error: marketing.error
    )
    |> Repo.update!()
  end

  defp marketing_webhook(config, inbound_url) do
    stream = ChannelConfig.marketing_stream()

    if config.message_stream == stream,
      do: %{id: nil, error: nil},
      else: postmark_webhook(config, inbound_url, stream, config.postmark_marketing_webhook_id)
  end

  defp postmark_webhook(config, inbound_url, stream, webhook_id) do
    attrs = %{
      url: inbound_url,
      username: inbound_username(),
      password: config.inbound_password,
      message_stream: stream
    }

    case Postmark.upsert_webhook(config.server_token, webhook_id, attrs) do
      {:ok, id} -> %{id: id, error: nil}
      {:error, reason} -> %{id: webhook_id, error: Postmark.describe_error(reason)}
    end
  end

  def register_brevo_webhook(%ChannelConfig{} = config, inbound_url) do
    changes =
      case Brevo.upsert_webhook(
             config.server_token,
             config.brevo_webhook_id,
             inbound_url,
             config.inbound_password
           ) do
        {:ok, webhook_id} -> [brevo_webhook_id: webhook_id, brevo_webhook_error: nil]
        {:error, reason} -> [brevo_webhook_error: Brevo.describe_error(reason)]
      end

    config
    |> Ecto.Changeset.change(changes)
    |> Repo.update!()
  end
end
