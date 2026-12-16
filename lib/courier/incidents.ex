defmodule Courier.Incidents do
  def report(failure, reason, ids \\ []) when is_binary(failure) do
    ids = for {key, value} <- ids, not is_nil(value), into: %{}, do: {key, to_string(value)}
    cause = cause(reason)

    Sentry.capture_message(failure,
      level: :error,
      fingerprint: [failure, cause | Enum.map(ids, fn {key, id} -> "#{key}:#{id}" end)],
      tags: Map.merge(ids, %{failure: failure, cause: cause})
    )

    :ok
  end

  defp cause(%module{}), do: inspect(module)
  defp cause(reason) when is_atom(reason), do: to_string(reason)

  defp cause({kind, detail}) when is_atom(kind) and (is_integer(detail) or is_atom(detail)),
    do: "#{kind}_#{detail}"

  defp cause(reason) when is_tuple(reason) and is_atom(elem(reason, 0)),
    do: to_string(elem(reason, 0))

  defp cause(_reason), do: "outra"
end
