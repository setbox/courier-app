defmodule Courier.Release do
  @app :courier

  alias Courier.Core.Apps
  alias Courier.Core.Apps.ChannelConfig

  def migrate do
    load_app()

    for repo <- repos() do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end
  end

  # sobelow_skip ["RCE.CodeModule"]
  def seed do
    load_app()

    for repo <- repos() do
      {:ok, _, _} =
        Ecto.Migrator.with_repo(repo, fn _repo ->
          Code.eval_file(Application.app_dir(@app, "priv/repo/seeds.exs"))
        end)
    end
  end

  def register_brevo_webhooks do
    configs =
      Apps.register_webhooks(
        :brevo,
        &"#{CourierWeb.Endpoint.url()}/webhooks/brevo/#{&1.id}"
      )

    Enum.each(configs, fn %{environment: environment} = config ->
      result = ChannelConfig.webhook_error(config) || "ok"
      IO.puts("#{environment.app.name} / #{environment.name}: #{result}")
    end)

    failed = Enum.count(configs, &ChannelConfig.webhook_error/1)
    IO.puts("#{length(configs) - failed} atualizados, #{failed} com erro")
  end

  def rollback(repo, version) do
    load_app()
    {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :down, to: version))
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    Application.ensure_all_started(:ssl)
    Application.ensure_loaded(@app)
  end
end
