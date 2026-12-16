# Decisões

Sabatina de 2026-11-10, que fechou o desenho da primeira entrega do envio de e-mail.

## Escopo e acesso

- **Sistema apartado da base do Obsidian.** O desenho anterior (template, regra, envelope, token no
  corpo) fica suspenso; a documentação vive aqui até o realinhamento.
- **Ferramenta só da Setbox.** Não existe organização nem tenant: todo usuário vê e configura todas as
  aplicações.
- **Sem cadastro público.** Usuário só nasce pelo seed por enquanto; gestão de usuários (convite,
  desativação) fica para depois.

## Aplicação, ambiente e configuração

- **Aplicação → ambientes.** Aplicação é o sistema cliente (Jayio, Punhado, PJ Park). Ambiente tem
  **nome livre** (local, dev, stage, prod, homolog...), com slug único dentro da aplicação. Nenhuma
  regra do sistema olha o nome.
- **Uma configuração por (ambiente, canal).** O ambiente pode ter e-mail hoje e SMS amanhã, cada canal
  com um provider. Na primeira entrega só existe e-mail → Postmark.
- **Mailtrap Sandbox como segundo provider de e-mail** (2026-11-10), substituído em 2026-11-20 pelo
  Sandbox do Courier (abaixo).
- **Sandbox do Courier no lugar do Mailtrap** (2026-11-20). O próprio Courier é o provider de teste
  (local, dev, stage): guarda o e-mail, mostra o conteúdo na tela de E-mails e não envia a ninguém.
  Não precisa de credencial, só de remetente. O e-mail vai a `sent` com `provider_message_id`
  `sandbox-<uuid>`, sem eventos de entrega. As configurações que usavam o Mailtrap viraram sandbox
  na migration. O que o Mailtrap fazia e o sandbox não faz (análise de spam e de HTML, SMTP, caixa
  compartilhada) ficou em issues. Desde 2026-12-09, trocar de provider não exige informar o token de novo.
- **Brevo como terceiro provider de e-mail** (2026-11-19). Envio por `POST /v3/smtp/email` com
  `api-key` e eventos por webhook transacional cadastrado ao salvar, como no Postmark. A API do Brevo
  recusa credencial na URL ("Enter valid notify url") e só aceita `auth` do tipo `bearer` (Basic
  só pela tela do Brevo), então o Courier cadastra a senha do ambiente como token Bearer e aceita,
  na entrada, Bearer ou o mesmo Basic Auth do Postmark (corrigido em 2026-11-20). O `messageId` vem com `<>` e os eventos às vezes sem:
  o Courier guarda sem os sinais. `deferred` é ignorado (o Brevo tenta de novo);
  `hard_bounce`, `soft_bounce` (desde 2026-12-16), `blocked` e `invalid_email` viram bounce. Respostas `400` a `403` falham na hora;
  o resto é transitório.
- **Vários providers por ambiente, um em uso** (2026-12-09). Cada ambiente guarda uma configuração por
  provider (`channel_configs`, única por ambiente, canal e provider), com credencial, remetente e
  webhook próprios, e só uma com `active`. A pessoa escolhe qual usar na tela do ambiente; salvar
  outra não muda a que está em uso. Vale para os e-mails novos e para os da fila, inclusive os que
  estão tentando de novo. Os eventos do provider anterior continuam chegando, porque cada webhook
  confere a senha da sua própria configuração. A troca automática em caso de falha fica para depois.
- **Excluir ambiente** (2026-12-11). Sem nenhum e-mail, estatística diária ou descadastro, o ambiente é
  apagado com as configurações de provider. Com histórico, a exclusão é lógica (`environments.deleted_at`):
  o token é apagado, e ele some das telas, dos filtros e do MCP, mas os e-mails, as falhas e as
  contagens do Painel continuam. Os e-mails da fila ainda saem e os eventos do provider ainda são
  gravados. O slug fica livre para um ambiente novo. O Courier não remove o webhook
  no Postmark ou no Brevo: ao excluir, avisa a pessoa para remover lá. Não há tela para restaurar. Exclusão lógica usa sempre a coluna `deleted_at`.
- **Tudo dentro da aplicação** (2026-12-11), com menu e rota `/apps` substituídos em 2026-12-16 por
  Aplicações na tela inicial (abaixo): o menu tem só Aplicações e Ajustes, e o logo abre o Painel.
  `/apps` abre a primeira aplicação da lista, e "Nova aplicação" fica no fim do menu lateral.
  A aplicação tem as abas Ambientes, E-mails, Falhas, Templates e Providers, com rotas em
  `/apps/:app_id/...`; as rotas antigas (`/falhas`, `/templates`, `/providers`) deixaram de
  existir. O clique no dia do gráfico do Painel abre os e-mails daquele dia: na aba E-mails da
  aplicação, se houver uma escolhida no filtro, ou na lista global. O MCP continua consultando todas.
- **Aplicação e ambiente separados** (2026-12-14): a aplicação tem só as abas Ambientes e Templates,
  que são dela. O resto pertence ao ambiente e fica nele, em abas: E-mails, Falhas, Providers,
  Destinatários e Configurações (token, webhook e excluir), nessa ordem. E-mails e Falhas mostram só
  o ambiente aberto, sem filtro de ambiente (`/apps/:app_id/environments/:id/emails` e `/falhas`). A
  lista de ambientes mostra o provider padrão de cada um e abre os e-mails dele. Saem as rotas
  `/apps/:app_id/emails`, `/apps/:app_id/falhas` e a aba Providers da aplicação. O clique no dia do
  gráfico do Painel abre sempre a lista global, com a aplicação e o ambiente do filtro.
- **Lista global de e-mails pelo gráfico** (2026-12-12): `/emails` mostra os e-mails de todas as
  aplicações, com filtro de aplicação e ambiente. Não tem item no menu: a entrada é o clique no dia do
  gráfico do Painel sem aplicação no filtro. O detalhe do e-mail continua dentro da aplicação.
- **Aplicações na tela inicial** (2026-12-16): a tela inicial abre com o menu lateral das aplicações, como no
  CRM. "Todas as aplicações" (`/`) é o Painel geral; cada aplicação abre as abas Painel
  (`/apps/:app_id`, o mesmo Painel só com os ambientes dela), Ambientes (`/apps/:app_id/environments`)
  e Templates. Saem o item Aplicações do trilho (o cubo abre a tela inicial) e a rota `/apps`.
- **Providers globais, credencial no ambiente** (2026-12-14): a tabela `providers` é a lista global,
  em Ajustes > Providers (`/providers`), sem credencial. Cada linha é uma integração que o Courier já
  sabe usar (Postmark, Brevo, Sandbox), com descrição e ativo. O nome é fixo pela integração, para o
  histórico e os filtros não mudarem de nome. Provider inativo não pode ser adicionado a ambiente
  nenhum até ser reativado; quem já usa continua enviando e editando. Na aba Providers do ambiente
  aparecem só os configurados, com "Adicionar provider" (ativos que o ambiente ainda não tem),
  Editar, Definir como padrão e Remover. Remover apaga a configuração e a credencial, avisa para
  tirar o webhook no provider e nunca vale para o padrão: troca-se o padrão antes. Excluir o
  ambiente fica só na aba Configurações. O MCP `list_providers` lê a tabela e diz se está ativo.
- **Aba Providers é só visão** (2026-11-19, removida em 2026-12-14): listava os providers e os
  ambientes que usam cada um; o provider padrão passou para a lista de ambientes. A credencial
  continua por ambiente; não há conta de provider compartilhada.
- **Credencial do provider cifrada com Cloak** (`Courier.Vault`, chave em `CLOAK_KEY`). A tela mostra
  só os últimos caracteres.
- **Remetente padrão na configuração**, com `from` opcional no pedido. Se o provider recusar
  (no Postmark, assinatura não verificada), o envio falha com o erro dele registrado.
- **Rastreio de abertura e clique** ligado ou desligado na configuração (padrão desligado), com
  `track_opens`/`track_links` opcionais no pedido.

## Tokens

- **`cl_`**: token do ambiente, para enviar e consultar. Um por ambiente; regenerar invalida o
  anterior na hora.
- **`pat_`**: token pessoal do usuário, global, para configuração por API. **Adiado**: a configuração
  só existe pela tela nesta entrega.
- **Hash, mostrado uma vez.** 32 bytes aleatórios depois do prefixo; o banco guarda o SHA-256 e os
  quatro últimos caracteres. Perdeu, regenera.
- Header da API: **`Api-Key`**.

## Pedido e resposta

- **Conteúdo vem pronto do cliente.** Obrigatórios: `to` (lista), `subject`, `html_body` e/ou
  `text_body`. Opcionais: `from`, `cc`, `bcc`, `reply_to`, `metadata`, `tag`, `message_stream`,
  `track_opens`, `track_links`. **Sem anexo.**
- **Vários destinatários, um envio.** O Postmark recebe um e-mail com todos; o Courier guarda status
  geral do e-mail e status por destinatário, porque os eventos do Postmark chegam por destinatário.
- **202 com validação antes.** Erro de token, de campo ou de configuração responde 4xx com código
  legível na hora. Aceito, responde `202` com `id` e `status: "queued"`.
- **`Idempotency-Key` opcional.** Mesma chave no mesmo ambiente em 24 horas devolve o pedido original
  sem reenviar.

## Envio e eventos

- **Oban envia.** Recusa permanente do Postmark (422, credencial inválida) marca `failed` na hora;
  erro transitório (5xx, 429, timeout) tenta até 10 vezes com backoff e depois marca `failed`.
- **Todos os eventos do Postmark** entram: Delivery, Bounce, SpamComplaint, Open, Click e
  SubscriptionChange.
- **Webhook do Postmark por ambiente**, com Basic Auth própria. O Courier cadastra sozinho pela API do
  Postmark ao salvar a configuração, e a tela mostra a URL e a credencial para cadastro manual.
- **Webhook para o cliente** por ambiente, assinado com HMAC-SHA256 (`Courier-Signature`). Só `2xx`
  conta como entregue; senão retenta com backoff por cerca de 24 horas. A tela mostra cada entrega e
  permite reenviar.

## Destinatários permitidos e bloqueados (2026-11-10)

- **Cada ambiente tem whitelist e blacklist** de destinatários, editadas na tela do ambiente.
- **Entrada**: e-mail exato (`ana@exemplo.com.br`) ou domínio inteiro (`@setbox.com.br`), sem
  diferenciar maiúsculas. Domínio não cobre subdomínio. Sem curinga.
- **Whitelist preenchida**: só endereços dela recebem. **Blacklist preenchida**: os dela não
  recebem, mesmo que estejam na whitelist.
- Vale para `to`, `cc` e `bcc`.
- **Um destinatário barrado recusa o pedido inteiro** (`422 recipient_not_allowed`, com os endereços
  em `details.recipients`). Nada é gravado nem enviado: o cliente decide o que fazer, e nunca sai um
  e-mail "pela metade" citando quem não recebeu.

## Categoria do e-mail (2026-11-20)

- **Todo e-mail tem categoria obrigatória: `transactional` ou `marketing`** (substitui o "só
  transacional" de 2026-11-10). Pedido sem ela é recusado com `422`. Os e-mails anteriores viraram
  `transactional` na migration.
- **Marketing no Postmark vai pelo stream `broadcast`** quando o pedido não informa `message_stream`:
  stream transacional não pode levar marketing. O server do Postmark precisa ter esse stream.
- **O Courier gera o descadastro do marketing**: link assinado por destinatário (`Phoenix.Token`, 2
  anos), cabeçalhos `List-Unsubscribe` e `List-Unsubscribe-Post` e o link no corpo (marcador
  `{{courier_unsubscribe_url}}` ou uma linha no fim). Por isso marketing tem um destinatário por
  e-mail. A página `/u/<token>` pede confirmação (um robô que abre links não descadastra); o POST,
  inclusive o de um clique sem CSRF, grava em `email_suppressions` e gera `email.subscription_change`.
  Marketing para quem saiu é recusado com `recipient_unsubscribed`; transacional segue.
- **Transacional pelo Brevo leva o `List-Unsubscribe` do Courier** (2026-11-20). O Brevo acrescenta o
  próprio cabeçalho em todo transacional que chega sem um, e o clique nele bloqueia o endereço para
  transacionais da conta inteira (magic link, recibo). O Brevo respeita o cabeçalho enviado em
  `headers`, então o Courier manda o seu, para o primeiro `to`, e o clique só descadastra do
  marketing. O corpo não muda. Postmark não acrescenta cabeçalho, e lá o transacional segue sem.

## Painel e falhas (2026-11-20)

- **Contadores diários em `email_daily_stats`**, por dia (horário de Brasília), ambiente, provider e
  categoria: enviados, entregues, com erro, não encontrado, devolvidos e spam. O e-mail some em 90
  dias, o contador fica, e por isso o Painel mostra 12 meses. `Courier.Workers.RebuildStats` recalcula
  de hora em hora os 7 dias fechados (90 na primeira vez); o dia de hoje é calculado na hora.
- **Não encontrado** é a devolução por endereço inexistente: `HardBounce` e `BadEmailAddress` no
  Postmark, `hard_bounce` e `invalid_email` no Brevo (`email_recipients.bounce_kind = not_found`). O
  resto da devolução é "devolvido".
- **O e-mail guarda o provider** que o enviou ou recusou (`emails.provider`), para o gráfico por provider
  não mudar quando o ambiente troca de provider.
- **Sandbox e ambiente `local` contam como os outros** (2026-12-16): aparecem no Painel (totais,
  gráficos e filtros), em `/emails`, em Falhas e no MCP. Substitui a decisão de 2026-12-09, que os
  deixava fora do Painel; os contadores sempre foram gravados, então o histórico volta junto. O e-mail que o
  Sandbox guardou conta como enviado e entregue: o Sandbox é o destino dele. Como não há evento de
  entrega, `Stats.series` iguala os entregues do Sandbox aos enviados na leitura, histórico incluído.
- **O clique no gráfico leva o filtro junto** (2026-12-16): "Problemas de entrega" abre `/emails` com o
  status "Com problema de entrega" (recusado, não encontrado, devolvido ou spam), e os três gráficos levam
  a categoria escolhida. Com filtro de problema, o período vale para o momento do problema, como no
  gráfico, e não para o do recebimento.
- **A etiqueta do e-mail mostra a situação da entrega** (2026-12-16), não só o aceite: `Emails.situation/1`
  dá Entregue, Não encontrado, Devolvido ou Marcado como spam. "Enviado" é o aceito pelo provider ainda
  sem confirmação de entrega. `emails.status` e a API não mudam.
- **Sem confirmação** (2026-12-16): total do Painel com os destinatários ainda em `pending` de e-mail aceito
  pelo provider, no dia do envio, fora o Sandbox. Explica a diferença entre enviados e entregues e abre
  `/emails` com o status "Enviado". É calculado na leitura, não gravado em `email_daily_stats`, porque a
  confirmação pode chegar dias depois; por isso só alcança os 90 dias da retenção.
- **`soft_bounce` do Brevo é devolução** (2026-12-16): o Brevo tenta de novo por 36 horas enquanto o e-mail está
  `deferred` e só manda `soft_bounce` quando desiste. Por isso `soft_bounce` vira "devolvido", com o motivo, e
  `deferred` segue ignorado: só entra o resultado final.
- **Recadastro de webhook do Brevo por comando** (2026-12-16): `bin/register_brevo_webhooks` atualiza todos os
  ambientes quando a lista de eventos muda. O botão "Cadastrar de novo" virou "Tentar de novo" e só aparece
  quando o webhook não está cadastrado ou o cadastro falhou, para qualquer provider.
- **Filtro do Painel** (2026-12-09): em duas etapas (aplicação, depois ambiente) e categorias em caixas
  de marcar; as duas marcadas, ou nenhuma, valem como todas.
- **Falhas** é uma aba do ambiente (`/apps/:app_id/environments/:id/falhas`): e-mails recusados pelo provider e destinatários devolvidos ou
  que marcaram spam, dentro da retenção de 90 dias.

## Consulta e retenção

- **Consultas**: por id, lista com filtros (status, destinatário, período, metadata,
  `Idempotency-Key`) e linha do tempo de eventos.
- **Retenção de 90 dias** para tudo. Metadados no Postgres; **corpo no MinIO**, gravado **antes** do
  202. MinIO fora do ar faz a API responder `503`, e o cliente retenta com a mesma `Idempotency-Key`.

## Acesso (2026-11-20)

- **Só conta Google.** Saíram o login por e-mail e senha, a confirmação por e-mail, a redefinição de
  senha e a tela de conta. A coluna `users.hashed_password` foi removida e os tokens de e-mail
  apagados; ficam só os tokens de sessão. O Google só confirma o e-mail de conta que já existe, então
  o administrador do seed é a porta de entrada. Dev usa o mesmo client OAuth da produção.

## MCP (2026-11-20)

- **MCP em `/mcp`, igual ao do PJ Park**: `anubis_mcp` com transporte HTTP e OAuth próprio (registro
  dinâmico de cliente, PKCE S256, tela de consentimento em `/oauth/authorize`, token por usuário em
  `users_tokens` com contexto `mcp`). Todo usuário do Courier pode autorizar; a conexão é revogada em
  "Acesso pelo MCP", no menu da conta.
- **Ferramentas de consulta**: `get_dashboard`, `list_failures`, `list_emails`, `get_email`, `list_apps`,
  `get_app`, `get_environment`, `list_providers`, `list_unsubscribes`, `search_audit`.
- **Ações com confirmação e motivo** (formulário do cliente MCP, ou `reason` e `confirm: true`):
  `send_test_email`, `redeliver_webhook`, `create_app`, `create_environment`, `delete_environment`, `update_recipient_lists`,
  `remove_unsubscribe`, `configure_email` (só Sandbox) e `generate_client_token`. Cada uma grava em `audit_logs` (ferramenta, ação, motivo, parâmetros), visível
  em "Auditoria".
- **Chave de provider e segredo de webhook não passam pelo MCP**, porque o que passa por ele fica no
  histórico da conversa. Exceção decidida em 2026-11-20: `generate_client_token` devolve o token `cl_`
  uma vez, para configurar uma aplicação sem abrir o painel; a auditoria guarda o pedido, nunca o token.

## Webhook por tipo de evento (2026-11-20)

- **Um webhook por ambiente, com os tipos escolhidos** (`environments.webhook_events`). Webhook novo nasce
  sem nenhum tipo marcado; os ambientes que já tinham URL ficaram com todos marcados na migration. Evento
  de tipo não marcado fica na linha do tempo do e-mail, mas não gera entrega. A tela avisa quando há URL
  sem nenhum tipo.
- **`email.not_found` é tipo próprio**: a devolução por endereço inexistente (`bounce_kind = not_found`)
  vira evento `not_found` na linha do tempo, na API de eventos e no webhook; `email.bounce` fica para as
  outras devoluções.
- **`configure_webhook` no MCP** cadastra URL e tipos e devolve o segredo `whsec_` uma vez, quando o
  ambiente ganha a primeira URL, no mesmo espírito de `generate_client_token`.

## Templates (2026-12-09)

- **O Courier guarda e renderiza os templates de e-mail.** A aplicação manda `template` (código) e
  `variables`; o pedido com conteúdo pronto continua valendo para quem não usa template. Motivo: o PJ
  Park tinha dezenas de e-mails montados no próprio código e passa a mandar só os dados.
- **Liquid pelo Solid.** EEx ficou de fora porque executa código Elixir: template editado na tela
  viraria execução de código no servidor. Liquid dá laço (`for`, `forloop`), condição (`if`, `case`) e
  filtros, sem acesso a nada além das variáveis. Modo estrito: variável ou filtro desconhecido é erro
  (`template_render_error`), não texto vazio. Filtros extras: `brl` (centavos), `data_br`,
  `data_extenso` e `plural`. Valor nulo ou vazio em `brl`, `data_br` e `data_extenso` vira "-"
  (2026-12-09), como o PJ Park fazia; valor de tipo errado continua erro.
- **Escape no HTML pelas variáveis.** O Solid não escapa a saída; o Courier escapa os textos das
  variáveis antes de renderizar o HTML. O texto usa as variáveis cruas.
- **Mensagem, layout e partial, por aplicação.** A mensagem aponta um layout, que a envolve por
  `{{ content }}`; partials entram por `{% render %}`. Código estável, único na aplicação.
- **Renderização no pedido.** O resultado vai para o MinIO como o corpo pronto, então o worker não
  muda e o erro de template volta na hora como `422`.
- **Um template ativo, com histórico.** Cada mudança de assunto, HTML ou texto gera uma versão
  imutável; o e-mail grava a versão usada. Sem publicação por ambiente: sandbox e produção da mesma
  aplicação usam o mesmo template.
- **O assunto é do template.** Pedido com `template` não aceita `subject` nem corpo.
- **Tela e MCP.** Templates em Integração, com pré-visualização pelas variáveis de exemplo. No MCP,
  `list_templates`, `get_template`, `preview_template` e `put_templates` (grava vários numa só
  confirmação, para migrar uma aplicação inteira).
