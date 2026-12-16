defmodule CourierWeb.Router do
  use CourierWeb, :router

  import CourierWeb.UserAuth
  import Oban.Web.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {CourierWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :unsubscribe do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :api_client do
    plug :accepts, ["json"]
    plug CourierWeb.Plugs.ClientAuth
  end

  scope "/api/v1", CourierWeb.Api do
    pipe_through :api_client

    post "/emails", EmailController, :create
    get "/emails", EmailController, :index
    get "/emails/:id", EmailController, :show
    get "/emails/:email_id/events", EmailController, :events
  end

  pipeline :mcp do
    plug :accepts, ["json"]
  end

  scope "/mcp" do
    pipe_through :mcp

    forward "/", Anubis.Server.Transport.StreamableHTTP.Plug, server: Courier.MCP.Server
  end

  forward "/.well-known/oauth-protected-resource", Anubis.Server.Transport.WellKnown,
    server: Courier.MCP.Server

  scope "/", CourierWeb do
    get "/.well-known/oauth-authorization-server", OAuthServerController, :metadata
    post "/oauth/register", OAuthServerController, :register
    post "/oauth/token", OAuthServerController, :token
  end

  scope "/u", CourierWeb do
    pipe_through :unsubscribe

    get "/:token", UnsubscribeController, :show
    post "/:token", UnsubscribeController, :create
  end

  scope "/webhooks", CourierWeb do
    pipe_through :api

    post "/postmark/:environment_id", PostmarkWebhookController, :create
    post "/brevo/:environment_id", BrevoWebhookController, :create
  end

  scope "/", CourierWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{CourierWeb.UserAuth, :require_authenticated}, CourierWeb.AppNav] do
      live "/", DashboardLive, :all
      live "/emails", EmailLive.All
      live "/apps/new", AppLive.Form, :new
      live "/apps/:app_id", DashboardLive, :app
      live "/apps/:app_id/environments", AppLive.Show
      live "/apps/:app_id/edit", AppLive.Form, :edit
      live "/apps/:app_id/environments/new", EnvironmentLive.Form, :new
      live "/apps/:app_id/environments/:id", EnvironmentLive.Show
      live "/apps/:app_id/environments/:id/edit", EnvironmentLive.Form, :edit
      live "/apps/:app_id/environments/:id/email", EnvironmentLive.EmailConfig
      live "/apps/:app_id/environments/:id/recipients", EnvironmentLive.Recipients
      live "/apps/:app_id/environments/:id/webhook", EnvironmentLive.Webhook
      live "/apps/:app_id/environments/:environment_id/emails", EmailLive.Index
      live "/apps/:app_id/environments/:environment_id/falhas", FailureLive
      live "/apps/:app_id/emails/:id", EmailLive.Show
      live "/apps/:app_id/templates", TemplateLive.Index
      live "/apps/:app_id/templates/new", TemplateLive.Form, :new
      live "/apps/:app_id/templates/:id", TemplateLive.Show
      live "/apps/:app_id/templates/:id/edit", TemplateLive.Form, :edit
      live "/providers", ProviderLive.Index
      live "/providers/new", ProviderLive.Form, :new
      live "/providers/:id/edit", ProviderLive.Form, :edit
      live "/mcp-acesso", McpLive
      live "/auditoria", AuditLive
    end

    get "/oauth/authorize", OAuthConsentController, :show
    post "/oauth/authorize", OAuthConsentController, :decide
  end

  scope "/" do
    pipe_through [:browser, :require_authenticated_user]

    oban_dashboard("/oban")
  end

  scope "/", CourierWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    live_session :redirect_if_user_is_authenticated,
      on_mount: [{CourierWeb.UserAuth, :mount_current_scope}] do
      live "/login", UserLive.Login, :new
    end
  end

  scope "/", CourierWeb do
    pipe_through [:browser]

    delete "/logout", UserSessionController, :delete
  end

  scope "/auth", CourierWeb do
    pipe_through [:browser]

    get "/portal", PortalAuthController, :request
    get "/portal/callback", PortalAuthController, :callback
  end

  if Application.compile_env(:courier, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: CourierWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
