# CLAUDE.md

## Como rodar

`make dev` sobe o app com IEx na **porta 4012** (porta fixa por plataforma Setbox). `make setup`
instala dependências, cria o banco, migra e roda o seed. `make` sozinho lista os alvos.

Seed: cria o administrador `jackson@setbox.com.br` (ou `ADMIN_EMAIL`; vazia vale como ausente), já
confirmado e sem senha: entra pelo portal. Conta que já existe não é tocada. Na release: `bin/seed`
(`Courier.Release.seed/0`).

E-mail: Postmark em produção (`POSTMARK_SERVER_API_TOKEN`, obrigatório: sem ele a release não sobe),
remetente de `MAIL_FROM_NAME`/`MAIL_FROM` (padrão `Courier <courier@setbox.com.br>`). Em dev,
`Swoosh.Adapters.Local` e `/dev/mailbox`.

Antes de fechar qualquer tarefa: `mix precommit`.

## Documentação

**A documentação do produto vive em `docs/`** (decisões, domínio, API, operação). Leia antes de
implementar. A base do Obsidian (`~/obsidian/setbox/produtos/courier/`) descreve um desenho anterior
(templates, regras, envelope) e **não vale** até ser realinhada: não implemente nada a partir dela.

## O que o Courier faz

Recebe pedidos de envio por API REST (`/api/v1`, header `Api-Key` com o token `cl_` do ambiente),
responde `202`, guarda (metadados no Postgres, corpo no MinIO) e enfileira no Oban, que entrega pelo
provider do ambiente. Hoje só e-mail, pelo Postmark, pelo Brevo ou pelo Sandbox do Courier (ambientes de
teste: o Courier guarda o e-mail, mostra em E-mails e não envia). Eventos do Postmark e do Brevo chegam por webhook e são
repassados à aplicação cliente por webhook assinado (HMAC). Retenção de 90 dias.

O conteúdo vem pronto (`html_body`/`text_body`) ou de um **template** guardado no Courier (`template` +
`variables`, Liquid pelo Solid, renderizado no pedido; contexto `Templates`, decidido em 2026-12-09).

Vocabulário: **aplicação** (`App`, tabela `apps`; não `Application`, que é a aplicação OTP),
**ambiente**, **configuração de canal**, **e-mail**, **destinatário**, **evento**, **entrega de
webhook**. Ferramenta interna da Setbox: não há organização nem tenant.

## Stack

Mesmas versões do `../../pjpark/pjpark-app`: Erlang 27.3.1, Elixir 1.18.3-otp-27, Phoenix 1.8,
LiveView 1.1, Ecto/Postgres com `binary_id`, Oban (painel em `/oban`, só autenticado), Req,
Swoosh, Tailwind v4 + daisyUI, **sem gettext**: mensagens em português escritas direto no código.

Contextos em `lib/courier/core/` (`Accounts`, `Apps`, `Emails`, `Templates`, `Webhooks`, `Storage`, `Stats`, `Unsubscribes`, `Audit`), conectores
em `lib/courier/connectors/` (`Portal`, `Postmark`, `Brevo`), workers em `lib/courier/workers/`, API em
`lib/courier_web/controllers/api/`. Segredos cifrados com `cloak_ecto` (`Courier.Vault`, chave em
`CLOAK_KEY`). Nos testes, Postmark, Brevo, MinIO e o HTTP do webhook de saída são trocados por dublês em
`test/support/stubs/`.

## MCP

`/mcp` igual ao do PJ Park (`anubis_mcp`, OAuth próprio em `Courier.OAuth`, consentimento em
`/oauth/authorize`, token por usuário). Ferramentas em `lib/courier/mcp/tools/`, auxiliares em
`Courier.MCP` (ação sempre por `Courier.MCP.write/4`: confirmação, motivo e `Courier.Core.Audit`).
Chave de provider e segredo de webhook não passam pelo MCP: `configure_email` só aceita o Sandbox do
Courier. As exceções são `generate_client_token` e `configure_webhook`, que devolvem uma vez o token `cl_` e o
segredo `whsec_` (decidido em 2026-11-20).

## Erros no Sentry

Organização `setbox`, projeto `courier`: `SENTRY_DSN` liga o envio, `SENTRY_ENVIRONMENT` separa o ambiente e `SENTRY_RELEASE` vem do build. Tudo passa por `Courier.SentryFilter` (tipo, arquivo, linha e ids): destinatário, assunto, corpo e resposta do provider nunca sai. Job só na última tentativa. Falha tratada é avisada com `Courier.Incidents.report/3` (código fixo, causa e ids); `Logger` sozinho não chega ao Sentry. E-mail recusado por causa do destinatário (Postmark 300 e 406) não avisa.

## Autenticação

**Entrada pelo portal da Setbox** (decidido em 2026-12-07; antes era só Google, desde 2026-11-20): o
portal (`internal/portal`) autentica com o Google e entrega ao Courier um acesso assinado. Não há
senha, cadastro, redefinição, confirmação por e-mail nem tela de conta.

- `/auth/portal` gera um `state` (sessão) e manda para `<PORTAL_URL>/sso/courier?state=...`. O portal,
  com a pessoa logada, volta para `/auth/portal/callback?token=...`.
- O token é `v1.<payload>.<assinatura>`, Ed25519, assinado com a chave privada do portal; o Courier só
  tem a pública (`PORTAL_PUBLIC_KEY`). `Courier.Connectors.Portal.verify/2` confere assinatura, `iss`
  (= `PORTAL_URL`), `aud` = `courier`, validade (60 s, folga de 30 s) e `nonce` = `state` da sessão,
  que é apagado no uso: token repetido não entra.
- O portal autentica, o Courier autoriza: só entra conta que já existe em `users`
  (`Accounts.get_user_for_sign_in/1`; o administrador do seed é a primeira). Conta não confirmada passa
  a confirmada ao entrar.
- Em dev e teste as chaves estão fixas em `config/dev.exs` e `config/test.exs`, em par com as do
  portal. `PORTAL_URL` padrão: `http://localhost:4014` em dev, `https://portal.setbox.com.br` em
  produção. No portal, o link do Courier no catálogo precisa de "Entrada pelo portal" = `courier`.
- Não há entrada direta pelo Google: o portal é a única porta.
- Sessão de 14 dias, em cookie assinado, gravada a cada entrada.
- A tela pública (`/login`) usa `CourierWeb.AuthLayout`, no desenho da Tela de acesso do guia:
  formulário em 30% à esquerda, com o cubo e o nome, e painel grafite (`#111111`) em 70% à direita,
  com o cubo cortado pelo canto e a frase do produto (abaixo de `lg` o painel não é renderizado). O
  `flash_group` fica fora da grade.

## Visual

Guia de estilos da Setbox 2.0 em `../../../divisoes/setbox/setbox-stylebook` (desenho do Planta com as
cores da Setbox). O tema daisyUI vem pronto do guia: `assets/css/setbox-daisyui.css` é cópia de
`dist/setbox-daisyui.css`, importada no `app.css`, e as fontes (Exo 2, Nunito, IBM Plex Mono) são cópia
de `dist/fonts/` em `priv/static/fonts/`; não edite as cópias, copie de novo quando a primeira linha
(versão e hash) mudar no guia. Ícones Tabler (`ti-*`, plugin em `assets/vendor/tabler.js`, traço 1,25).

- **Moldura** (`Layouts.app`, atributo `active`): trilho grafite com o cubo no topo, que abre a tela
  inicial (`/`), e a área Ajustes; menu lateral da área (`<.nav_lateral>`) e barra com a trilha
  "área / tela", o seletor de tema e a conta. Na tela inicial o menu lista "Todas as aplicações"
  (Painel geral) e as aplicações (`@nav_apps`, do `CourierWeb.AppNav`), e cada uma abre as abas Painel
  (`DashboardLive` filtrado), Ambientes e Templates (`<.app_header>`). O Sandbox é um
  provider como os outros em gráfico, contagem, filtro e lista, e o ambiente `local` também conta. O ambiente abre as abas E-mails, Falhas, Providers, Destinatários e Configurações
  (`<.environment_header>`), em `/apps/:app_id/environments/:id/...`. O que pertence ao ambiente no
  banco fica no ambiente; o que é da aplicação, na aplicação. Tela nova entra numa área ou aba
  existente.
- **Dois vermelhos:** `primary` (#AF0914) é a ação, um botão primário por tela; `accent` (#FB0D1C) é a
  marca: item ativo (`bg-accent/12`), foco, cubo e primeira série de gráfico.
- **Ações:** em lista e consulta, no topo, à direita do título, no slot `:novo` do `<.header>`:
  secundárias em contorno e a principal por último. Em formulário, no rodapé `<.acoes>`. O destrutivo
  fica sempre embaixo, à esquerda, no slot `:destrutiva` do `<.acoes>`, com `variant="destrutivo"`. Nada de `btn-soft`,
  `btn-error` chapado ou `btn-ghost` fora do ícone da barra.
- **Estado** em `<.pilula estado={:ok | :atencao | :erro | :info | :neutro}>` (`Format.estado/1`), nunca
  `badge`. Número e data em `.tabular`; ausência é traço. Estado vazio em `<.empty_state>`, sobre a grade.
- Aviso em toast com filete (`success` na confirmação). Componentes em `CourierWeb.PanelComponents`
  (`card`, `card_section`, `back_link`, `empty_state`, `pilula`, `simbolo`, `acoes`, `segmentos`,
  `nav_lateral`) e gráficos de linha em `CourierWeb.ChartComponents`. Cores sempre por token, nunca hex
  fixo, para os dois temas funcionarem.
- Tela de app em **largura total**, sem largura máxima em cartão, lista, tabela ou formulário (campos em
  grade `sm:grid-cols-2 xl:grid-cols-3`).

**Formulário nunca divide a tela com listagem ou detalhe.** Criar, editar e configurar abrem
sempre uma tela própria (`/new`, `/:id/edit`, `/:id/<assunto>`), com um `<.card>` contendo os campos
empilhados e, no `<.acoes>` do fim, "Cancelar" (volta) e "Salvar" (`variant="primary"`); salvar volta
para o detalhe com aviso. Listagem e detalhe só mostram dados e ações de um clique (botão que navega
para o formulário, regenerar token, reenviar webhook). Exceção: os filtros de busca de uma listagem.
Referência: `AppLive.Form`, `EnvironmentLive.Form`, `EnvironmentLive.EmailConfig`.

**Lista clicável dentro de cartão** (`<.card>` com `<.link>` por linha e `hover:bg-base-200`): o
`card` já recorta o conteúdo (`overflow-hidden`) para o hover não apagar os cantos arredondados.
Não tire isso; por consequência, menu suspenso (dropdown) não vai dentro de `<.card>`.

**Botão ao lado de campo**, se um dia for inevitável: mesma altura do `<.input>` (36px, ou seja, sem `btn-sm`) e alinhado ao campo, não ao fundo da linha, para não desalinhar quando o campo mostra erro.
Confira com screenshot.

