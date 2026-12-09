defmodule Courier.Core.Templates.PartialFileSystem do
  @behaviour Solid.FileSystem

  @impl true
  def read_template_file(name, %{partials: partials, field: field}) do
    case Map.fetch(partials, name) do
      {:ok, partial} -> {:ok, Map.get(partial, field) || ""}
      :error -> {:error, %Solid.FileSystem.Error{reason: "Partial não encontrado: #{name}"}}
    end
  end
end
