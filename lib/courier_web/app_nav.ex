defmodule CourierWeb.AppNav do
  import Phoenix.Component, only: [assign: 3]

  alias Courier.Core.Apps

  def on_mount(:default, _params, _session, socket),
    do: {:cont, assign(socket, :nav_apps, Apps.list_apps())}
end
