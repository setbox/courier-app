defmodule Courier.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    :logger.add_handler(:sentry_handler, Sentry.LoggerHandler, %{
      config: %{rate_limiting: [max_events: 10, interval: :timer.minutes(1)]}
    })

    children = [
      CourierWeb.Telemetry,
      Courier.Repo,
      Courier.Vault,
      {DNSCluster, query: Application.get_env(:courier, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Courier.PubSub},
      {Oban, Application.fetch_env!(:courier, Oban)},
      {Courier.MCP.Server,
       transport: {:streamable_http, start: true},
       authorization: Courier.MCP.Server.authorization_config()},
      # Start to serve requests, typically the last entry
      CourierWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Courier.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    CourierWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
