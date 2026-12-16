# Operação

## Variáveis de ambiente (produção)

| Variável | Obrigatória | Uso |
|---|---|---|
| `DATABASE_URL` | sim | Postgres |
| `SECRET_KEY_BASE` | sim | Phoenix |
| `PHX_HOST` | sim | Monta a URL do webhook do Postmark (`https://<host>/webhooks/postmark/<ambiente>`) e do Brevo (`/webhooks/brevo/<ambiente>`) |
| `CLOAK_KEY` | sim | Chave AES-256 (base64, 32 bytes) que cifra Server Tokens e segredos. **Perder a chave torna as credenciais ilegíveis**: guarde fora da VPS (issue #1). Gere com `openssl rand -base64 32` |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | sim | Credencial do MinIO |
| `S3_HOST` | sim | Host do MinIO na rede interna |
| `S3_PORT`, `S3_SCHEME`, `S3_BUCKET` | não | Padrões `9000`, `http://`, `courier` |
| `POSTMARK_SERVER_API_TOKEN` | sim | Mailer do próprio Courier (hoje sem e-mail de sistema: a entrada é só pelo portal). Não é usado no envio das aplicações, que usa o token de cada ambiente |
| `MAIL_FROM`, `MAIL_FROM_NAME` | não | Remetente desses e-mails |
| `PORTAL_PUBLIC_KEY` | não | Chave pública da entrada pelo portal (par da `SSO_PRIVATE_KEY` do portal). Sem ela ninguém entra |
| `PORTAL_URL` | não | Padrão `https://portal.setbox.com.br` |
| `ADMIN_EMAIL` | não | Seed do administrador (entra pelo portal) |

Sem `CLOAK_KEY`, `S3_HOST` ou as credenciais do MinIO, a release não sobe.

## MinIO

Bucket `courier`, privado. O corpo de cada e-mail fica em
`<app_id>/<environment_id>/<AAAA>/<MM>/<email_id>.json`. O seed (`bin/seed`) cria o bucket se não
existir.

Em dev, o MinIO compartilhado de `~/workspace/setbox/infra/local/docker/minio/latest` (porta 9000), com
a credencial no `.envrc` (`AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`).

## Postmark

Cada ambiente usa o Server Token do seu próprio server no Postmark. Ao salvar a configuração, o Courier
cadastra (ou atualiza) dois webhooks no server, um no stream transacional e outro no `broadcast` (de
marketing), com todos os eventos, apontando para
`/webhooks/postmark/<environment_id>` com Basic Auth `courier:<senha do ambiente>`. Se o cadastro
falhar, o erro aparece na tela e a configuração continua salva; dá para usar "Tentar de novo" (só aparece
sem cadastro válido) ou cadastrar à mão.

Em dev o Postmark não alcança `localhost`, então os eventos de entrega não chegam; o envio funciona.

## Brevo

Na tela do e-mail do ambiente, escolha "Brevo" e informe a API Key (SMTP & API → API Keys). O
remetente precisa estar verificado no Brevo. Ao salvar, o Courier cadastra um webhook transacional
(`POST /v3/webhooks`) com os eventos `delivered`, `hardBounce`, `softBounce`, `blocked`, `invalid`, `spam`,
`opened`, `click` e `unsubscribed`, apontando para `https://<host>/webhooks/brevo/<ambiente>` com a senha do ambiente como token
Bearer: a API do Brevo recusa credencial na URL e só aceita `auth` Bearer. Cadastrado à mão pela
tela do Brevo, use Basic Auth com o usuário `courier` e a mesma senha. Rastreio de abertura e clique é ligado na
conta do Brevo, não por e-mail. O Brevo limita a 40 webhooks por conta.

A lista de eventos fica no Brevo. Quando ela mudar no código (`@events` em `Courier.Connectors.Brevo`), rode
uma vez depois do deploy, com o app no ar:

```sh
docker exec courier-app bin/register_brevo_webhooks
```

O comando atualiza o webhook de todos os ambientes com Brevo, com a credencial já guardada, e lista o
resultado de cada um. Necessário no deploy que incluiu `softBounce` (2026-12-16).

## Trocar de provider

Na tela do ambiente, na aba Providers, escolha o outro provider em "Adicionar provider", salve a credencial,
e depois clique em "Definir como padrão". Só aparecem ali os providers ativos em Ajustes > Providers que o
ambiente ainda não tem. A troca vale na hora, também para os e-mails que ainda estão na fila. E-mail que já
falhou não é reenviado. O remetente precisa estar verificado nos dois providers.

Para tirar o provider antigo do ambiente, use "Remover" (não aparece no padrão). Isso apaga a configuração e a
credencial; os eventos que ele mandar depois, como abertura e clique de e-mails antigos, deixam de entrar.

## Sandbox do Courier

Para ambientes de teste (local, dev, stage). Na tela do e-mail do ambiente, escolha "Sandbox do
Courier" e informe só o remetente. A aplicação envia pela API como sempre; o Courier guarda o e-mail
e não envia a ninguém. O conteúdo (HTML e texto) fica em E-mails, filtrando pelo ambiente, com o aviso
"Sandbox" no detalhe. Não há webhook nem eventos de entrega.

## Filas (Oban)

| Fila | Concorrência | Worker |
|---|---|---|
| `emails` | 20 | `Courier.Workers.SendEmail` |
| `webhooks` | 10 | `Courier.Workers.DeliverWebhook` |
| `maintenance` | 1 | `Courier.Workers.PurgeExpired` (cron `0 6 * * *`, UTC) e `Courier.Workers.RebuildStats` (cron `10 * * * *`) |

Painel em `/oban`, só com login.

## Retenção

90 dias para tudo: o job diário apaga os e-mails mais antigos (com destinatários, eventos e entregas)
e o corpo no MinIO, em lotes de 500.

## MCP

Endereço do conector: `https://courier.setbox.com.br/mcp` (em dev, `http://localhost:4012/mcp`). No
claude.ai, em Configurações, Conectores, adicione um conector personalizado com esse endereço: o Claude
abre a tela de autorização do Courier (entrada pelo portal) e a conexão aparece em "Acesso pelo MCP".
Metadados OAuth em `/.well-known/oauth-authorization-server` e `/.well-known/oauth-protected-resource`.

