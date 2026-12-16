defmodule Courier.Core.AppsTest do
  use Courier.DataCase, async: true

  import Courier.MessagingFixtures

  alias Courier.Connectors.{BrevoStub, PostmarkStub}
  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  describe "apps and environments" do
    test "derives the slug from the name" do
      {:ok, app} = Apps.create_app(%{name: "PJ Park"})
      assert app.slug == "pj-park"

      {:ok, environment} = Apps.create_environment(app, %{name: "Homologação"})
      assert environment.slug == "homologacao"
    end

    test "rejects a duplicated environment in the same app" do
      environment = environment_fixture(name: "prod")
      {:error, changeset} = Apps.create_environment(environment.app, %{name: "prod"})
      assert "já existe nesta aplicação" in errors_on(changeset).app_id
    end
  end

  describe "deleting an environment" do
    test "removes it with its configs when nothing was sent" do
      {environment, token} = configured_environment_fixture()

      assert {:ok, :removed} = Apps.delete_environment(environment)
      refute Apps.get_environment_with_deleted(environment.id)
      refute Apps.get_environment_by_client_token(token)
      assert Apps.list_email_configs(environment) == []
    end

    test "soft deletes it when there are emails and hides it" do
      {environment, token} = configured_environment_fixture()
      email = email_fixture(environment)

      assert {:ok, :soft_deleted} = Apps.delete_environment(environment)
      assert Courier.Core.Emails.get_email!(email.id).environment.id == environment.id
      deleted = Apps.get_environment_with_deleted(environment.id)
      assert deleted.deleted_at
      refute deleted.client_token_hash
      refute deleted.client_token_hint

      refute Apps.get_environment(environment.id)
      refute Apps.get_environment_by_client_token(token)
      assert Apps.get_app!(environment.app_id).environments == []
      refute environment.id in Enum.map(Apps.list_environments(), & &1.id)
      refute environment.id in Enum.map(Apps.list_environments_using(:postmark), & &1.id)

      assert {:ok, _} = Apps.create_environment(environment.app, %{name: environment.name})
    end

    test "soft deletes it when only the daily stats or the unsubscribes remain" do
      with_stats = environment_fixture()

      Repo.insert!(%Courier.Core.Stats.DailyStat{
        day: ~D[2026-01-01],
        environment_id: with_stats.id,
        provider: :postmark,
        category: :transactional,
        sent: 3
      })

      with_unsubscribe = environment_fixture()

      Repo.insert!(%Courier.Core.Unsubscribes.Suppression{
        environment_id: with_unsubscribe.id,
        address: "ana@exemplo.com.br"
      })

      assert {:ok, :soft_deleted} = Apps.delete_environment(with_stats)
      assert {:ok, :soft_deleted} = Apps.delete_environment(with_unsubscribe)
    end

    test "deleting twice keeps the first date and reports it is gone" do
      {environment, _token} = configured_environment_fixture()
      email_fixture(environment)

      assert {:ok, :soft_deleted} = Apps.delete_environment(environment)
      first = DateTime.add(DateTime.utc_now(:second), -60)

      environment.id
      |> Apps.get_environment_with_deleted()
      |> Ecto.Changeset.change(deleted_at: first)
      |> Repo.update!()

      assert {:error, :not_found} = Apps.delete_environment(environment)
      assert Apps.get_environment_with_deleted(environment.id).deleted_at == first

      removed = environment_fixture()
      assert {:ok, :removed} = Apps.delete_environment(removed)
      assert {:error, :not_found} = Apps.delete_environment(removed)
    end

    test "leaves the active providers" do
      {environment, _token} = brevo_environment_fixture()
      email_fixture(environment)
      app = Apps.get_app!(environment.app_id)
      assert Apps.active_providers(app)[environment.id] == :brevo

      assert {:ok, :soft_deleted} = Apps.delete_environment(environment)
      refute Map.has_key?(Apps.active_providers(app), environment.id)
    end
  end

  describe "client token" do
    test "stores only the hash and finds the environment by the token" do
      environment = environment_fixture()
      {:ok, environment, token} = Apps.regenerate_client_token(environment)

      assert "cl_" <> _ = token
      assert environment.client_token_hint == String.slice(token, -4, 4)
      refute environment.client_token_hash == token
      assert Apps.get_environment_by_client_token(token).id == environment.id
    end

    test "regenerating invalidates the previous token" do
      environment = environment_fixture()
      {:ok, environment, old} = Apps.regenerate_client_token(environment)
      {:ok, _environment, new} = Apps.regenerate_client_token(environment)

      refute Apps.get_environment_by_client_token(old)
      assert Apps.get_environment_by_client_token(new)
    end

    test "ignores tokens without the prefix" do
      refute Apps.get_environment_by_client_token("whatever")
    end
  end

  describe "email config" do
    test "saves the config and registers the Postmark webhook" do
      environment = environment_fixture()

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{"server_token" => "abcd-1234", "from_email" => "a@exemplo.com.br"},
          "https://courier.test/hook"
        )

      assert config.server_token == "abcd-1234"
      assert config.server_token_hint == "1234"
      assert config.postmark_webhook_id == 1234
      assert is_binary(config.inbound_password)

      assert_received {:postmark_request, opts}
      assert opts[:json]["Url"] == "https://courier.test/hook"
      assert opts[:json]["HttpAuth"]["Password"] == config.inbound_password
      assert opts[:json]["MessageStream"] == "outbound"

      assert config.postmark_marketing_webhook_id == 1234
      assert_received {:postmark_request, opts}
      assert opts[:json]["MessageStream"] == "broadcast"
      assert opts[:json]["Url"] == "https://courier.test/hook"
    end

    test "a marketing webhook failure keeps the transactional one and shows the error" do
      PostmarkStub.respond_with(fn opts ->
        if opts[:json]["MessageStream"] == "broadcast",
          do: {:ok, %{status: 422, body: %{"ErrorCode" => 1226, "Message" => "No stream"}}},
          else: {:ok, %{status: 200, body: %{"ID" => 55}}}
      end)

      {environment, _token} = configured_environment_fixture()
      config = Apps.email_config(environment)

      assert config.postmark_webhook_id == 55
      assert is_nil(config.postmark_marketing_webhook_id)

      assert ChannelConfig.webhook_error(config) ==
               "Marketing (stream broadcast): Postmark 1226: No stream"
    end

    test "keeps the server token when the field comes empty" do
      {environment, _token} = configured_environment_fixture()

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{"server_token" => "", "from_email" => "b@exemplo.com.br"},
          "https://courier.test/hook"
        )

      assert config.server_token == "server-token-1234"
      assert config.from_email == "b@exemplo.com.br"
    end

    test "records the Postmark error when the webhook registration fails" do
      environment = environment_fixture()

      PostmarkStub.respond_with(fn _opts ->
        {:ok, %{status: 401, body: %{"ErrorCode" => 10, "Message" => "Bad token"}}}
      end)

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{"server_token" => "x", "from_email" => "a@exemplo.com.br"},
          "https://courier.test/hook"
        )

      assert config.postmark_webhook_error == "Postmark 10: Bad token"
    end

    test "requires the server token on the first save" do
      environment = environment_fixture()

      {:error, changeset} =
        Apps.save_email_config(environment, %{"from_email" => "a@exemplo.com.br"}, "u")

      assert errors_on(changeset).server_token
    end

    test "saves a sandbox config without a token and without touching any provider" do
      environment = environment_fixture()

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{"provider" => "sandbox", "from_email" => "a@exemplo.com.br"},
          "u"
        )

      assert config.provider == :sandbox
      assert is_nil(config.server_token)
      assert ChannelConfig.ready?(config)
      refute_received {:postmark_request, _}
      refute_received {:brevo_request, _}
    end

    test "switching to the sandbox drops the provider token" do
      {environment, _token} = configured_environment_fixture()

      {:ok, config} = Apps.save_email_config(environment, %{"provider" => "sandbox"}, "u")

      assert config.provider == :sandbox
      assert is_nil(config.server_token)
      assert is_nil(config.server_token_hint)
      assert is_nil(config.postmark_webhook_id)
    end

    test "saves a Brevo config and registers the webhook with Basic Auth in the URL" do
      environment = environment_fixture()

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{
            "provider" => "brevo",
            "server_token" => "xkeysib-9876",
            "from_email" => "a@exemplo.com.br"
          },
          "https://courier.test/webhooks/brevo/#{environment.id}"
        )

      assert config.provider == :brevo
      assert config.brevo_webhook_id == 77
      assert is_nil(config.brevo_webhook_error)
      assert ChannelConfig.ready?(config)

      assert_received {:brevo_request, opts}
      assert opts[:method] == :post
      assert opts[:url] == "https://brevo.test/webhooks"
      assert {"api-key", "xkeysib-9876"} in opts[:headers]
      assert opts[:json]["type"] == "transactional"
      assert "delivered" in opts[:json]["events"]
      assert "softBounce" in opts[:json]["events"]
      refute "deferred" in opts[:json]["events"]

      assert opts[:json]["url"] == "https://courier.test/webhooks/brevo/#{environment.id}"
      assert opts[:json]["auth"] == %{"type" => "bearer", "token" => config.inbound_password}

      refute_received {:postmark_request, _}
    end

    test "registers again the webhooks of every environment of the provider" do
      {first, _token} = brevo_environment_fixture()
      {second, _token} = brevo_environment_fixture()
      {deleted, _token} = brevo_environment_fixture()
      {_postmark, _token} = configured_environment_fixture()
      email_fixture(deleted)
      {:ok, :soft_deleted} = Apps.delete_environment(deleted)

      first
      |> Apps.email_config()
      |> Ecto.Changeset.change(brevo_webhook_id: 78)
      |> Repo.update!()

      BrevoStub.respond_with(fn opts ->
        if opts[:url] == "https://brevo.test/webhooks/78",
          do: {:ok, %{status: 401, body: %{"message" => "Key not found"}}},
          else: {:ok, %{status: 204, body: ""}}
      end)

      configs = Apps.register_webhooks(:brevo, &"https://courier.test/webhooks/brevo/#{&1.id}")

      assert Enum.sort(Enum.map(configs, & &1.environment_id)) ==
               Enum.sort([first.id, second.id])

      assert Apps.email_config(first).brevo_webhook_error == "Brevo: Key not found"
      assert is_nil(Apps.email_config(second).brevo_webhook_error)
      second_url = "https://courier.test/webhooks/brevo/#{second.id}"

      assert_received {:brevo_request,
                       [
                         method: :put,
                         url: _,
                         headers: _,
                         json: %{"url" => ^second_url},
                         receive_timeout: _,
                         retry: _
                       ]}
    end

    test "updates the existing Brevo webhook and creates it again when gone" do
      {environment, _token} = brevo_environment_fixture()
      config = Apps.email_config(environment)
      assert_received {:brevo_request, _create}

      config = Apps.register_webhook(config, "https://courier.test/hook")
      assert_received {:brevo_request, opts}
      assert opts[:method] == :put
      assert opts[:url] == "https://brevo.test/webhooks/77"
      assert config.brevo_webhook_id == 77

      BrevoStub.respond_with(fn opts ->
        case opts[:method] do
          :put -> {:ok, %{status: 404, body: %{"code" => "document_not_found"}}}
          :post -> {:ok, %{status: 201, body: %{"id" => 88}}}
        end
      end)

      assert Apps.register_webhook(config, "https://courier.test/hook").brevo_webhook_id == 88
    end

    test "keeps the Brevo error when the webhook is refused" do
      BrevoStub.respond_with(fn _ ->
        {:ok, %{status: 401, body: %{"code" => "unauthorized", "message" => "Key not found"}}}
      end)

      {:ok, config} =
        Apps.save_email_config(
          environment_fixture(),
          %{"provider" => "brevo", "server_token" => "bad", "from_email" => "a@exemplo.com.br"},
          "https://courier.test/hook"
        )

      assert config.brevo_webhook_error == "Brevo: unauthorized: Key not found"
      assert ChannelConfig.webhook_error(config) == config.brevo_webhook_error
    end

    test "a second provider is saved without replacing the active one" do
      {environment, _token} = configured_environment_fixture()
      assert Apps.email_config(environment).postmark_webhook_id

      {:ok, config} =
        Apps.save_email_config(
          environment,
          %{"provider" => "brevo", "server_token" => "xkeysib-1"},
          "https://courier.test/hook"
        )

      assert is_nil(config.postmark_webhook_id)
      assert config.brevo_webhook_id == 77
      refute config.active
      assert config.from_email == "naoresponda@exemplo.com.br"
      assert Apps.email_config(environment).provider == :postmark
      assert Apps.email_config(environment).postmark_webhook_id
    end

    test "activating a provider switches back and forth keeping both credentials" do
      {environment, _token} = configured_environment_fixture()
      attrs = %{"provider" => "brevo", "server_token" => "xkeysib-1"}
      {:ok, _} = Apps.save_email_config(environment, attrs, "u")

      assert {:ok, %{provider: :brevo, active: true}} =
               Apps.activate_email_provider(environment, :brevo)

      assert Apps.email_config(environment).server_token == "xkeysib-1"
      assert environment.id in Enum.map(Apps.list_environments_using(:brevo), & &1.id)
      refute environment.id in Enum.map(Apps.list_environments_using(:postmark), & &1.id)

      assert {:ok, _} = Apps.activate_email_provider(environment, :postmark)
      assert {:ok, _} = Apps.activate_email_provider(environment, :postmark)
      assert Apps.email_config(environment).server_token == "server-token-1234"
      assert [%{active: true}, %{active: false}] = Apps.list_email_configs(environment)

      assert {:error, :provider_not_configured} =
               Apps.activate_email_provider(environment, :sandbox)

      assert Apps.email_config(environment).provider == :postmark
    end

    test "maps the active provider of each environment and lists them by provider" do
      {postmark, _token} = configured_environment_fixture()
      app = Apps.get_app!(postmark.app_id)
      {brevo, _token} = brevo_environment_fixture(app: app, name: "stage")
      {other, _token} = brevo_environment_fixture()

      assert Apps.active_providers(app) == %{postmark.id => :postmark, brevo.id => :brevo}
      assert other.id in Enum.map(Apps.list_environments_using(:brevo), & &1.id)

      ids = Enum.map(Apps.list_environments_using(:brevo), & &1.id)
      assert brevo.id in ids
      refute postmark.id in ids
    end

    test "a new provider requires its own token" do
      {environment, _token} = configured_environment_fixture()

      {:error, changeset} =
        Apps.save_email_config(
          environment,
          %{"provider" => "brevo"},
          "u"
        )

      assert "informe a API Key do Brevo" in errors_on(changeset).server_token
    end
  end

  describe "recipient lists" do
    test "parses one entry per line, lowercases and removes duplicates" do
      environment = environment_fixture()

      {:ok, environment} =
        Apps.update_recipient_lists(environment, %{
          "allowed_recipients" => "@Setbox.com.br\nana@exemplo.com.br, ANA@exemplo.com.br",
          "blocked_recipients" => ""
        })

      assert environment.allowed_recipients == ["@setbox.com.br", "ana@exemplo.com.br"]
      assert environment.blocked_recipients == []
    end

    test "rejects invalid entries" do
      environment = environment_fixture()

      {:error, changeset} =
        Apps.update_recipient_lists(environment, %{"blocked_recipients" => "ana\n@x"})

      assert ["entradas inválidas: ana, @x"] = errors_on(changeset).blocked_recipients
    end

    test "whitelist restricts and blacklist blocks" do
      open = %Courier.Core.Apps.Environment{
        allowed_recipients: [],
        blocked_recipients: ["spam@exemplo.com.br"]
      }

      assert Courier.Core.Apps.Environment.recipient_allowed?(open, "ana@exemplo.com.br")
      refute Courier.Core.Apps.Environment.recipient_allowed?(open, "SPAM@exemplo.com.br")

      closed = %Courier.Core.Apps.Environment{
        allowed_recipients: ["@setbox.com.br", "ana@exemplo.com.br"],
        blocked_recipients: ["ex@setbox.com.br"]
      }

      assert Courier.Core.Apps.Environment.recipient_allowed?(closed, "jackson@setbox.com.br")
      assert Courier.Core.Apps.Environment.recipient_allowed?(closed, "ana@exemplo.com.br")
      refute Courier.Core.Apps.Environment.recipient_allowed?(closed, "bia@exemplo.com.br")
      refute Courier.Core.Apps.Environment.recipient_allowed?(closed, "x@sub.setbox.com.br")
      refute Courier.Core.Apps.Environment.recipient_allowed?(closed, "ex@setbox.com.br")
    end
  end

  describe "client webhook" do
    test "generates the secret once when the url is first set" do
      environment = environment_fixture()

      {:ok, environment, secret} =
        Apps.update_webhook(environment, %{"webhook_url" => "https://app.test/hook"})

      assert "whsec_" <> _ = secret

      {:ok, _environment, nil} =
        Apps.update_webhook(environment, %{"webhook_url" => "https://app.test/other"})
    end

    test "rejects invalid urls" do
      environment = environment_fixture()
      {:error, changeset} = Apps.update_webhook(environment, %{"webhook_url" => "ftp://x"})
      assert errors_on(changeset).webhook_url
    end
  end

  describe "webhook events" do
    alias Courier.Core.{Emails, Webhooks}

    test "only the chosen event types become deliveries" do
      {environment, _token} = Courier.MessagingFixtures.configured_environment_fixture()

      {:ok, environment, _secret} =
        Apps.update_webhook(environment, %{
          "webhook_url" => "https://app.test/hook",
          "webhook_events" => ["", "failed"]
        })

      assert environment.webhook_events == [:failed]

      email = Courier.MessagingFixtures.email_fixture(environment)
      {:ok, _} = Emails.mark_sent(email, "pm-x", :postmark)
      assert Webhooks.list_deliveries(email) == []

      other = Courier.MessagingFixtures.email_fixture(environment)
      {:ok, _} = Emails.mark_failed(other, 422, "recusado", :postmark)
      assert [_] = Webhooks.list_deliveries(other)
    end
  end

  describe "global providers" do
    test "lists the registered providers in the catalog order" do
      assert Enum.map(Apps.list_providers(), & &1.adapter) == [:postmark, :brevo, :sandbox]
      assert Apps.unregistered_adapters() == []

      assert {:error, changeset} =
               Apps.create_provider(%{"adapter" => "brevo", "description" => "Outro"})

      assert "já está cadastrado" in errors_on(changeset).adapter
    end

    test "an inactive provider cannot be added until it is reactivated" do
      environment = environment_fixture()
      brevo = Apps.get_provider_by_adapter(:brevo)
      {:ok, brevo} = Apps.set_provider_active(brevo, false)

      assert Apps.available_providers(environment) == [:postmark, :sandbox]

      attrs = %{"provider" => "brevo", "server_token" => "xkeysib-1", "from_email" => "a@b.com"}
      assert {:error, :provider_inactive} = Apps.save_email_config(environment, attrs, "u")

      {:ok, _brevo} = Apps.set_provider_active(brevo, true)
      assert {:ok, %{provider: :brevo}} = Apps.save_email_config(environment, attrs, "u")
      assert Apps.available_providers(environment) == [:postmark, :sandbox]
    end

    test "an environment keeps using a provider inactivated later" do
      {environment, _token} = brevo_environment_fixture()
      {:ok, _} = Apps.set_provider_active(Apps.get_provider_by_adapter(:brevo), false)

      attrs = %{"provider" => "brevo", "from_email" => "outro@exemplo.com.br"}

      assert {:ok, %{from_email: "outro@exemplo.com.br"}} =
               Apps.save_email_config(environment, attrs, "u")

      assert Apps.email_config(environment).provider == :brevo
    end
  end

  describe "removing a provider from the environment" do
    test "removes a configured provider but never the default one" do
      {environment, _token} = configured_environment_fixture()
      attrs = %{"provider" => "brevo", "server_token" => "xkeysib-1"}
      {:ok, _} = Apps.save_email_config(environment, attrs, "u")

      assert {:error, :default_provider} = Apps.delete_email_config(environment, :postmark)
      assert {:ok, %{provider: :brevo}} = Apps.delete_email_config(environment, :brevo)
      assert {:error, :not_found} = Apps.delete_email_config(environment, :brevo)
      assert [%{provider: :postmark, active: true}] = Apps.list_email_configs(environment)
      assert :brevo in Apps.available_providers(environment)
    end
  end
end
