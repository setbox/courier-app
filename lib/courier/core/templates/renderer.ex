defmodule Courier.Core.Templates.Renderer do
  alias Courier.Core.Templates.PartialFileSystem
  alias Courier.Core.Unsubscribes

  @months ~w(janeiro fevereiro março abril maio junho julho agosto setembro outubro novembro dezembro)

  def parse(nil), do: {:ok, nil}

  def parse(source) when is_binary(source) do
    case Solid.parse(source) do
      {:ok, template} -> {:ok, template}
      {:error, error} -> {:error, Exception.message(error)}
    end
  end

  def render(message, partials, variables) when is_map(variables) do
    raw = Map.put(variables, "courier_unsubscribe_url", Unsubscribes.placeholder())
    escaped = raw |> escape() |> Map.put("courier_unsubscribe_url", Unsubscribes.placeholder())

    with {:ok, subject} <- render_field(message.subject, raw, partials, :text),
         {:ok, html} <- render_body(message, :html, escaped, partials),
         {:ok, text} <- render_body(message, :text, raw, partials) do
      {:ok, %{subject: single_line(subject), html_body: html, text_body: text}}
    end
  end

  defp render_body(message, field, variables, partials) do
    with {:ok, content} <- render_field(Map.get(message, field), variables, partials, field) do
      case message.layout do
        nil ->
          {:ok, content}

        layout ->
          render_field(
            Map.get(layout, field),
            Map.put(variables, "content", content),
            partials,
            field
          )
      end
    end
  end

  defp render_field(source, _variables, _partials, _field) when source in [nil, ""],
    do: {:ok, nil}

  defp render_field(source, variables, partials, field) do
    with {:ok, template} <- parse(source) do
      template
      |> Solid.render(variables,
        strict_variables: true,
        strict_filters: true,
        custom_filters: &filter/2,
        file_system: {PartialFileSystem, %{partials: partials, field: field}}
      )
      |> case do
        {:ok, result, []} -> {:ok, IO.iodata_to_binary(result)}
        {:ok, _result, errors} -> {:error, describe(errors)}
        {:error, errors, _partial} -> {:error, describe(errors)}
      end
    end
  end

  defp describe(errors), do: Enum.map_join(errors, "; ", &Exception.message/1)

  defp single_line(nil), do: nil
  defp single_line(subject), do: subject |> String.replace(~r/\s+/, " ") |> String.trim()

  defp escape(value) when is_binary(value), do: Solid.HTML.html_escape(value)
  defp escape(value) when is_list(value), do: Enum.map(value, &escape/1)
  defp escape(%{} = value), do: Map.new(value, fn {key, item} -> {key, escape(item)} end)
  defp escape(value), do: value

  defp filter(name, [value]) when name in ~w(brl data_br data_extenso) and value in [nil, ""],
    do: {:ok, "-"}

  defp filter("brl", [cents]) when is_integer(cents), do: {:ok, brl(cents)}

  defp filter("data_br", [value]) when is_binary(value) do
    case date(value) do
      {:ok, date} -> {:ok, Calendar.strftime(date, "%d/%m/%Y")}
      :error -> :error
    end
  end

  defp filter("data_extenso", [value]) when is_binary(value) do
    case date(value) do
      {:ok, date} -> {:ok, "#{date.day} de #{Enum.at(@months, date.month - 1)} de #{date.year}"}
      :error -> :error
    end
  end

  defp filter("plural", [count, singular, plural]) when is_integer(count),
    do: {:ok, if(count == 1, do: singular, else: plural)}

  defp filter(_name, _args), do: :error

  defp date(value) do
    case Date.from_iso8601(value) do
      {:ok, date} ->
        {:ok, date}

      {:error, _} ->
        case DateTime.from_iso8601(value) do
          {:ok, datetime, _offset} -> {:ok, DateTime.to_date(datetime)}
          {:error, _} -> :error
        end
    end
  end

  defp brl(cents) do
    sign = if cents < 0, do: "-", else: ""
    absolute = abs(cents)
    reais = absolute |> div(100) |> Integer.to_string() |> thousands()
    centavos = absolute |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{sign}R$ #{reais},#{centavos}"
  end

  defp thousands(digits) do
    digits
    |> String.reverse()
    |> String.graphemes()
    |> Enum.chunk_every(3)
    |> Enum.map_join(".", &Enum.join/1)
    |> String.reverse()
  end
end
