defmodule Courier.SentryFilterTest do
  use ExUnit.Case, async: true

  alias Courier.{Incidents, SentryFilter, SentryStub}

  test "request, user, job arguments and stack values never leave" do
    sent =
      [
        exception: %KeyError{key: :email, term: %{nome: "Maria"}},
        stacktrace: [{Courier.Repo, :get, ["maria@exemplo.com"], [file: ~c"lib/x.ex", line: 1]}],
        request: %{url: "https://app/x?token=segredo"},
        user: %{email: "a@b.com"},
        extra: %{args: %{"id" => "123"}}
      ]
      |> Sentry.Event.create_event()
      |> SentryFilter.before_send()

    assert sent.request == %Sentry.Interfaces.Request{}
    assert sent.user == %{}
    assert sent.extra == %{}

    assert [%{value: "mensagem omitida, veja o log", stacktrace: %{frames: [frame]}}] =
             sent.exception

    assert frame.vars == %{}
  end

  test "an incident leaves with its code, cause and ids only" do
    Incidents.report("falha.teste", {:rejected, 400, "maria@exemplo.com"}, item_id: "i1")

    assert [event] = SentryStub.events()
    assert event.message.formatted == "falha.teste"
    assert event.tags.cause == "rejected"
    assert event.tags.item_id == "i1"
    refute inspect(event) =~ "maria@exemplo.com"
  end

  test "a loose message leaves without its text" do
    sent =
      [message: "falha com maria@exemplo.com"]
      |> Sentry.Event.create_event()
      |> SentryFilter.before_send()

    refute inspect(sent) =~ "maria@exemplo.com"
  end

  test "a job is reported only on its last attempt" do
    refute SentryFilter.report_job?(nil, %{attempt: 1, max_attempts: 3})
    assert SentryFilter.report_job?(nil, %{attempt: 3, max_attempts: 3})
  end

  test "a page that does not exist is not a failure, but the same error in a job is" do
    event = Sentry.Event.create_event(exception: %Ecto.NoResultsError{message: "nada"})

    assert SentryFilter.before_send(event) == nil
    assert SentryFilter.before_send(%{event | tags: %{oban_worker: "X"}})
  end
end
