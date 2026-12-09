defmodule Courier.Core.TemplatesTest do
  use Courier.DataCase, async: true

  import Courier.Core.AccountsFixtures
  import Courier.MessagingFixtures

  alias Courier.Core.Templates

  setup do
    app = app_fixture()

    layout =
      template_fixture(app, %{
        "code" => "base",
        "kind" => "layout",
        "html" =>
          "<html><body>{{ content }}<a href=\"{{ courier_unsubscribe_url }}\">sair</a></body></html>",
        "text" => "{{ content }}\n--\nPJ"
      })

    template_fixture(app, %{
      "code" => "botao",
      "kind" => "partial",
      "html" => "<a href=\"{{ url }}\">{{ rotulo }}</a>",
      "text" => "{{ rotulo }}: {{ url }}"
    })

    message =
      template_fixture(app, %{
        "code" => "pendency_digest",
        "layout_id" => layout.id,
        "subject" =>
          "{{ pendencias | size | plural: 'Uma pendência', 'Pendências' }} para {{ nome }}",
        "html" =>
          "<ul>{% for p in pendencias %}<li>{{ forloop.index }}. {{ p.titulo }} ({{ p.valor | brl }}, {{ p.prazo | data_br }})</li>{% endfor %}</ul>{% if urgente %}<b>urgente</b>{% endif %}{% render 'botao', url: url, rotulo: 'Ver' %}",
        "text" =>
          "{% for p in pendencias %}- {{ p.titulo }}\n{% endfor %}{% render 'botao', url: url, rotulo: 'Ver' %}",
        "sample_variables" => %{
          "nome" => "Ana",
          "urgente" => false,
          "url" => "https://x.test/p",
          "pendencias" => []
        }
      })

    %{app: app, layout: layout, message: message}
  end

  defp variables(overrides \\ %{}) do
    Map.merge(
      %{
        "nome" => "Ana <Souza>",
        "urgente" => true,
        "url" => "https://x.test/p?a=1&b=2",
        "pendencias" => [
          %{"titulo" => "DAS & DARF", "valor" => 123_456, "prazo" => "2026-12-20"},
          %{"titulo" => "Alvará", "valor" => 990, "prazo" => "2027-01-05"}
        ]
      },
      overrides
    )
  end

  test "renders loops, conditionals, filters, partials and the layout", %{app: app} do
    assert {:ok, template, rendered} = Templates.render(app.id, "pendency_digest", variables())

    assert template.code == "pendency_digest"
    assert rendered.subject == "Pendências para Ana <Souza>"
    assert rendered.html_body =~ "<li>1. DAS &amp; DARF (R$ 1.234,56, 20/12/2026)</li>"
    assert rendered.html_body =~ "<li>2. Alvará (R$ 9,90, 05/01/2027)</li>"
    assert rendered.html_body =~ "<b>urgente</b>"
    assert rendered.html_body =~ ~s(<a href="https://x.test/p?a=1&amp;b=2">Ver</a>)
    assert rendered.html_body =~ "<html><body><ul>"
    assert rendered.html_body =~ ~s(href="{{courier_unsubscribe_url}}")
    assert rendered.text_body =~ "- DAS & DARF\n- Alvará\nVer: https://x.test/p?a=1&b=2"
    assert rendered.text_body =~ "--\nPJ"
  end

  test "escapes variables in the html but not in the text", %{app: app} do
    vars =
      variables(%{
        "pendencias" => [
          %{"titulo" => "<script>x</script>", "valor" => 1, "prazo" => "2026-12-20"}
        ]
      })

    assert {:ok, _template, rendered} = Templates.render(app.id, "pendency_digest", vars)

    refute rendered.html_body =~ "<script>"
    assert rendered.html_body =~ "&lt;script&gt;"
    assert rendered.text_body =~ "<script>x</script>"
  end

  test "an empty value or date shows a dash, an invalid one is a render error", %{app: app} do
    empty = variables(%{"pendencias" => [%{"titulo" => "DAS", "valor" => nil, "prazo" => nil}]})

    assert {:ok, _template, rendered} = Templates.render(app.id, "pendency_digest", empty)
    assert rendered.html_body =~ "DAS (-, -)"

    invalid =
      variables(%{"pendencias" => [%{"titulo" => "DAS", "valor" => "10", "prazo" => nil}]})

    assert {:error, {:template_render_error, _message}} =
             Templates.render(app.id, "pendency_digest", invalid)
  end

  test "a missing variable is a render error", %{app: app} do
    assert {:error, {:template_render_error, message}} =
             Templates.render(app.id, "pendency_digest", Map.delete(variables(), "url"))

    assert message =~ "url"
  end

  test "only messages are rendered by code", %{app: app} do
    assert {:error, :unknown_template} = Templates.render(app.id, "base", %{})
    assert {:error, :unknown_template} = Templates.render(app.id, "nao_existe", %{})

    assert {:error, :unknown_template} =
             Templates.render(app_fixture().id, "pendency_digest", %{})
  end

  test "previews with the sample variables", %{message: message} do
    assert {:ok, %{subject: "Pendências para Ana"}} = Templates.preview(message)
  end

  test "invalid Liquid does not save", %{app: app} do
    assert {:error, changeset} =
             Templates.create_template(app, %{
               "code" => "quebrado",
               "subject" => "Oi",
               "html" => "{% for x in %}"
             })

    assert [message] = errors_on(changeset).html
    assert message =~ "Liquid inválido"
  end

  test "the layout must be a layout of the same app", %{message: message} do
    other_layout = template_fixture(app_fixture(), %{"code" => "base", "kind" => "layout"})

    assert {:error, changeset} =
             Templates.update_template(message, %{"layout_id" => other_layout.id})

    assert errors_on(changeset).layout_id == ["deve ser um layout desta aplicação"]
  end

  test "a content change bumps the version and keeps the history", %{message: message} do
    user = user_fixture()

    assert {:ok, updated} = Templates.update_template(message, %{"subject" => "Novo"}, user)
    assert updated.version == 2

    assert {:ok, same} = Templates.update_template(updated, %{"description" => "Resumo"}, user)
    assert same.version == 2

    versions = Templates.get_template!(message.id).versions
    assert Enum.map(versions, & &1.version) == [2, 1]
    assert hd(versions).subject == "Novo"
    assert hd(versions).user_id == user.id
  end

  test "put_templates upserts by code with the layout by code, all or nothing", %{app: app} do
    assert {:ok, [created, updated]} =
             Templates.put_templates(app, [
               %{
                 "code" => "welcome",
                 "layout" => "base",
                 "subject" => "Oi",
                 "html" => "<p>Oi</p>"
               },
               %{"code" => "botao", "kind" => "partial", "html" => "<a>{{ rotulo }}</a>"}
             ])

    assert created.layout_id == Templates.get_template_by_code(app.id, "base").id
    assert updated.version == 2

    assert {:error, message} =
             Templates.put_templates(app, [
               %{"code" => "outro", "subject" => "Oi", "html" => "<p>Oi</p>"},
               %{"code" => "ruim", "layout" => "nao_existe", "subject" => "Oi", "html" => "x"}
             ])

    assert message =~ "ruim: layout_id"
    refute Templates.get_template_by_code(app.id, "outro")
  end
end
