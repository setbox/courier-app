defmodule CourierWeb.EmailFilters do
  alias Courier.Core.Emails
  alias CourierWeb.Format

  @situations [:queued, :sent, :delivered, :failed, :not_found, :bounced, :spam]

  def status_options do
    [{"Todos os status", ""}, {"Com problema de entrega", "problem"}] ++
      Enum.map(@situations, &{Format.email_situation(&1), &1})
  end

  def category_options do
    [{"Todas as categorias", ""}] ++
      Enum.map([:transactional, :marketing], &{Format.category(&1), &1})
  end

  def problem?(filters), do: problem_types(filters["status"]) != nil

  def to_keyword(filters) do
    from = Format.parse_local(filters["from_date"])
    to = Format.parse_local(filters["to_date"], :end)

    status =
      case {problem_types(filters["status"]), filters["status"]} do
        {nil, "delivered"} -> [delivered: true, from_date: from, to_date: to]
        {nil, "sent"} -> [awaiting: true, from_date: from, to_date: to]
        {nil, status} -> [status: status, from_date: from, to_date: to]
        {types, _status} -> [problem: %{types: types, from: from, to: to}]
      end

    filters
    |> Map.drop(["status", "from_date", "to_date"])
    |> Enum.map(fn
      {"hide_local", value} -> {:hide_local, value == "true"}
      {"category", value} -> {:category, category(value)}
      {key, value} -> {String.to_existing_atom(key), value}
    end)
    |> Enum.concat(status)
  end

  defp problem_types("problem"), do: Emails.failure_types()

  defp problem_types(status),
    do: Enum.find_value(Emails.failure_types(), &(Atom.to_string(&1) == status && [&1]))

  defp category("transactional"), do: :transactional
  defp category("marketing"), do: :marketing
  defp category(_value), do: nil
end
