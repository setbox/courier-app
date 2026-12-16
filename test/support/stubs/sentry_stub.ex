defmodule Courier.SentryStub do
  alias Courier.SentryFilter

  @events :sentry_stub_events

  def events, do: Process.get(@events, []) |> Enum.reverse()

  def before_send(event) do
    sent = SentryFilter.before_send(event)
    Process.put(@events, [sent | Process.get(@events, [])])
    sent
  end
end
