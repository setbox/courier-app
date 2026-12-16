# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :courier, :scopes,
  user: [
    default: true,
    module: Courier.Core.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :binary_id,
    schema_table: :users,
    test_data_fixture: Courier.Core.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :courier,
  ecto_repos: [Courier.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true]

config :courier, Oban,
  engine: Oban.Engines.Basic,
  repo: Courier.Repo,
  shutdown_grace_period: :timer.seconds(80),
  queues: [default: 10, emails: 20, webhooks: 10, maintenance: 1],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 30},
    {Oban.Plugins.Lifeline, rescue_after: :timer.minutes(30)},
    {Oban.Plugins.Cron,
     crontab: [
       {"0 6 * * *", Courier.Workers.PurgeExpired},
       {"10 * * * *", Courier.Workers.RebuildStats}
     ]}
  ]

config :ex_aws,
  json_codec: Jason,
  access_key_id: {:system, "AWS_ACCESS_KEY_ID"},
  secret_access_key: {:system, "AWS_SECRET_ACCESS_KEY"}

config :courier, :postmark, base_url: "https://api.postmarkapp.com"
config :courier, :brevo, base_url: "https://api.brevo.com/v3"

# Configures the endpoint
config :courier, CourierWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: CourierWeb.ErrorHTML, json: CourierWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Courier.PubSub,
  live_view: [signing_salt: "8KT/lApV"]

# Configures the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :courier, Courier.Mailer, adapter: Swoosh.Adapters.Local

config :courier, :mail_from, {"Courier", "courier@setbox.com.br"}
config :courier, :mail_reply_to, "contato@setbox.com.br"

config :courier, :env, config_env()

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  courier: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.7",
  courier: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configures Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

config :sentry,
  before_send: {Courier.SentryFilter, :before_send},
  in_app_otp_apps: [:courier],
  integrations: [
    oban: [
      capture_errors: true,
      should_report_error_callback: &Courier.SentryFilter.report_job?/2
    ]
  ]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
