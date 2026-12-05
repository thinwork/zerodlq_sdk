# ZeroDLQ para o navegador (JavaScript e TypeScript)

Envia a falha da tela para um endpoint do **backend da sua aplicação**, que a repassa à API do ZeroDLQ com a chave. Sem dependências de produção.

```
navegador  --(JWT do seu usuário)-->  seu backend (relay)  --(chave zdlq_)-->  ZeroDLQ
```

> **A chave `zdlq_` nunca vai para o navegador.** Ela dá acesso aos dados do sistema e qualquer pessoa conseguiria copiá-la. Este cliente recusa URL, cabeçalho ou corpo que contenha `zdlq_`.

## Instalação

O pacote ainda não está publicado no npm. Gere-o a partir deste repositório:

```sh
cd front/javascript
npm install
npm run build
npm pack
```

No seu projeto:

```sh
npm install caminho/para/zerodlq-web-0.1.0.tgz
```

> **Nunca instale `zerodlq-web` pelo nome** (`npm install zerodlq-web`): enquanto não o publicarmos, o que estiver no registro com esse nome não é nosso.

O pacote é ESM e usa `fetch`, `AbortSignal.timeout` e campos privados de classe. Em navegador sem eles, nada é enviado ou o empacotador precisa transpilar.

## Começando

```ts
import { ZeroDLQNavegador } from "zerodlq-web";

const zerodlq = new ZeroDLQNavegador({
  url: "/api/falhas", // endpoint do SEU backend
  cabecalhos: async () => ({ Authorization: `Bearer ${await tokenDoUsuario()}` }),
});

await zerodlq.enviar({ mensagem: "pedido 000", erro_mensagem: "serviço indisponível" });
```

| Opção | Para quê |
|---|---|
| `url` | Endpoint do seu backend: caminho relativo ou `https://`. `http://` só em `localhost`, `127.0.0.1` e `[::1]`. |
| `cabecalhos` | Objeto fixo ou função (pode ser `async`), chamada a cada envio. |
| `timeoutMs` | Tempo máximo do envio. Padrão: 10000. |
| `aoNaoEnviar` | Recebe o motivo quando o envio não acontece. |
| `fetch` | Substituto do `fetch` global (testes). |

Campos de `enviar`: `mensagem` e `erro_mensagem` (obrigatórios), `erro_classe`, `stack_trace`, `id_origem`, `correlation_id`, `ocorrido_em`.

## Comportamento

- `enviar` nunca rejeita: devolve `true` ou `false`. Uma falha no envio não quebra a tela.
- A construção do cliente **lança erro** se a configuração for insegura (chave `zdlq_` ou `http://` fora da máquina). É para aparecer no desenvolvimento.
- Nada da página, do usuário ou stack é coletado: vai só o que você passar, mais os seus cabeçalhos. O navegador acrescenta os cabeçalhos HTTP usuais dele.
- Sem repetição automática e sem fila: o que não foi enviado se perde.
- No máximo 10 envios simultâneos; o excedente é descartado.
- Redirecionamento não é seguido, porque o JWT vai no cabeçalho.

## Dado pessoal

O que você envia fica gravado. Mande o mínimo e mascare antes. Veja em [openapi.yaml](../../openapi.yaml) o que a API mascara e o que não mascara.

## O que o seu backend (relay) precisa fazer

O navegador não é confiável. O endpoint que recebe a falha deve:

1. Validar o JWT (ou a sessão) do usuário.
2. Limitar tamanho e taxa.
3. Aceitar só inclusão.
4. Copiar apenas os campos permitidos, um a um.
5. Fixar `tipo_origem` e `origem` no servidor.
6. Ler a chave de um cofre ou variável de ambiente.
7. Restringir o CORS às origens da sua aplicação.

Exemplo completo: [relay em Supabase Edge Function](exemplos/supabase/).

## Segurança de transporte

O TLS é o do navegador: o cliente não fixa versão, cifra nem curva. A partir de qual versão cada navegador usa a troca de chaves híbrida X25519MLKEM768 não foi verificado.

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios. São trechos para o seu projeto de front; `npm run check` confere os tipos.

## Desenvolvimento

Os testes rodam o `.ts` direto: use Node.js 22.18 ou superior. Eles não usam rede; o teste do relay usa o SDK de [back/typescript](../../back/typescript/) a partir do código-fonte.

```sh
npm test
npm run build
npm run check  # rode build antes
```

**Verificado:** build, testes e tipos no CI com Node.js 22.18.0, 24 e 26; o envio pelo `relay.ts` (em Node.js 24) até uma instância de teste da API. Não verificado: nenhum navegador real.
