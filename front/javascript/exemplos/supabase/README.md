# Relay em Supabase Edge Function

Recebe a falha do navegador, valida o JWT do usuário do Supabase e a repassa ao ZeroDLQ com o SDK de servidor. A chave fica nos *secrets* do projeto.

> **Estado:** as regras do relay (`relay.ts`) têm testes em Node.js. No CI, a entrada (`index.ts`) passa em `deno check` e é executada no Deno por [entrada_teste.ts](entrada_teste.ts), com ambiente simulado, chaves geradas na hora e um ZeroDLQ falso. A função **não foi executada** no ambiente local do Supabase nem em um projeto real. Teste no seu projeto antes de usar.

| Arquivo | O que tem |
|---|---|
| `functions/zerodlq-falhas/index.ts` | Entrada: autenticação com `@supabase/server` e leitura dos secrets. |
| `functions/zerodlq-falhas/relay.ts` | CORS, tamanho, taxa, campos permitidos e chamada ao ZeroDLQ. |

## Publicar

Copie a pasta `functions/zerodlq-falhas` para `supabase/functions/` do seu projeto e, junto dela, o SDK de servidor, que é um único arquivo sem dependências. A partir da raiz deste repositório:

```sh
cp -r front/javascript/exemplos/supabase/functions/zerodlq-falhas SEU_PROJETO/supabase/functions/
cp back/typescript/src/index.ts SEU_PROJETO/supabase/functions/zerodlq-falhas/zerodlq.ts
```

No seu projeto, com a [CLI do Supabase](https://supabase.com/docs/guides/functions):

```sh
supabase secrets set ZERODLQ_URL=https://zerodlq.exemplo.invalid
supabase secrets set ZERODLQ_CHAVE=zdlq_xxxxxxxx...
supabase secrets set ORIGENS_PERMITIDAS=https://app.exemplo.invalid
supabase functions deploy zerodlq-falhas
```

Deixe `verify_jwt` ligado (o padrão): não use `--no-verify-jwt`. `ORIGENS_PERMITIDAS` aceita várias origens separadas por vírgula, sem barra no final.

## No navegador

```ts
const zerodlq = new ZeroDLQNavegador({
  url: "https://SEU-PROJETO.supabase.co/functions/v1/zerodlq-falhas",
  cabecalhos: async () => {
    const { data } = await supabase.auth.getSession();
    return { Authorization: `Bearer ${data.session?.access_token}` };
  },
});
```

Sem usuário logado, a função responde 401 e `enviar` devolve `false`.

## Regras aplicadas

- JWT validado por `withSupabase({ auth: "user" })`, e só o papel `authenticated` passa. A validação usa as chaves públicas do projeto (*JWT signing keys* assimétricas); projeto que ainda assina com o segredo compartilhado legado precisa migrar.
- **Quem pode se cadastrar pode registrar falhas.** Com cadastro aberto ou *anonymous sign-ins* ligados, restrinja mais em `index.ts`.
- Corpo de até 16 KB.
- 20 envios por usuário por minuto.
- Só `POST`, só inclusão. Campos copiados: `mensagem`, `erro_mensagem`, `erro_classe`, `stack_trace`, `id_origem`, `correlation_id`, `ocorrido_em`.
- `tipo_origem` é `api` e `origem` é `POST /app-web`, fixos no servidor. Sem `id_origem`, o relay gera um.
- CORS só para as origens listadas. CORS protege o navegador do usuário, não a função: quem chama fora do navegador não passa por ele; a barreira é o JWT.
- A resposta não repete o erro da API; o log recebe só o status.

## Limite do limitador

A contagem fica **na memória de cada instância** da função. Instâncias nascem e morrem conforme a plataforma, e várias podem atender ao mesmo tempo: o teto real pode ser maior que 20 por minuto. Serve para conter laço de erro, não abuso deliberado. Para um teto garantido, conte em uma tabela do banco ou em um Redis.
