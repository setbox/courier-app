defmodule Courier.SentryFilter do
  alias Sentry.Interfaces.Message
  alias Sentry.Interfaces.Request

  @safe_messages [
    ArithmeticError,
    FunctionClauseError,
    RuntimeError,
    UndefinedFunctionError
  ]

  @tags [:request_id]

  @omitted "mensagem omitida, veja o log"

  def report_job?(_worker, job), do: job.attempt >= job.max_attempts

  def before_send(event) do
    if not_a_failure?(event), do: nil, else: clean(event)
  end

  defp not_a_failure?(%{tags: %{oban_worker: _worker}}), do: false

  defp not_a_failure?(%{original_exception: exception}) when is_exception(exception),
    do: Plug.Exception.status(exception) in 400..499

  defp not_a_failure?(_event), do: false

  defp clean(event) do
    %{
      event
      | request: %Request{},
        user: %{},
        extra: %{},
        breadcrumbs: [],
        attachments: [],
        message: message(event.message, event.tags),
        exception: Enum.map(event.exception, &exception(&1, event.original_exception)),
        threads: event.threads && Enum.map(event.threads, &without_vars/1),
        tags: Map.merge(event.tags, tags())
    }
  end

  defp exception(exception, %module{}) when module in @safe_messages, do: without_vars(exception)
  defp exception(exception, _original), do: without_vars(%{exception | value: @omitted})

  defp message(nil, _tags), do: nil

  defp message(%Message{formatted: failure}, %{failure: failure}) when is_binary(failure),
    do: %Message{message: failure, formatted: failure, params: []}

  defp message(%Message{message: template}, _tags) do
    text =
      if is_binary(template) and String.contains?(template, "%s"), do: template, else: @omitted

    %Message{message: text, formatted: text, params: []}
  end

  defp without_vars(%{stacktrace: %{frames: frames} = stacktrace} = item) when is_list(frames) do
    %{item | stacktrace: %{stacktrace | frames: Enum.map(frames, &%{&1 | vars: %{}})}}
  end

  defp without_vars(item), do: item

  defp tags do
    for {key, value} <- Logger.metadata(), key in @tags, not is_nil(value), into: %{} do
      {key, to_string(value)}
    end
  end
end
