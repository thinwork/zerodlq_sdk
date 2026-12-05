# ZeroDLQ para Angular

Camada fina sobre o [cliente de navegador](../javascript/): um provider e um `ErrorHandler`. Para Angular 22.

> **A chave `zdlq_` nunca vai para o navegador.** A falha vai para o backend da sua aplicação, que a repassa à API. Leia o que o backend precisa fazer no [README do cliente de navegador](../javascript/README.md#o-que-o-seu-backend-relay-precisa-fazer).

## Instalação

Os pacotes ainda não estão publicados no npm. Gere os dois a partir deste repositório:

```sh
cd front/javascript
npm install && npm run build && npm pack
cd ../angular
npm install && npm run build && npm pack
```

No seu projeto, instale **os dois no mesmo comando**:

```sh
npm install caminho/para/zerodlq-web-0.1.0.tgz caminho/para/zerodlq-angular-0.1.0.tgz
```

> **Nunca instale `zerodlq-web` ou `zerodlq-angular` pelo nome** (`npm install zerodlq-web`): enquanto não os publicarmos, o que estiver no registro com esses nomes não é nosso. Por isso `zerodlq-web` é um *peer* opcional: o npm não o busca sozinho, e sem o `.tgz` dele o build falha por módulo não encontrado.

## Configurar

```ts
import { ApplicationConfig, inject, provideBrowserGlobalErrorListeners } from "@angular/core";
import { provideZeroDLQ, provideZeroDLQErrorHandler } from "zerodlq-angular";

export const appConfig: ApplicationConfig = {
  providers: [
    provideBrowserGlobalErrorListeners(),
    provideZeroDLQ(() => {
      const sessao = inject(Sessao); // o seu serviço de autenticação
      return {
        url: "/api/falhas",
        cabecalhos: async () => ({ Authorization: `Bearer ${await sessao.token()}` }),
      };
    }),
    provideZeroDLQErrorHandler((erro) => ({
      mensagem: "erro não tratado na tela",
      erro_mensagem: erro instanceof Error ? erro.message : String(erro),
    })),
  ],
};
```

| Função | Faz |
|---|---|
| `provideZeroDLQ(opcoes)` | Disponibiliza `ZeroDLQNavegador` para `inject()`. Aceita o objeto ou uma função que o devolve. As opções são as do [cliente de navegador](../javascript/README.md#começando). |
| `provideZeroDLQErrorHandler(mapear)` | Opcional. Mantém o `console.error` padrão e envia o que `mapear(erro)` devolver; `null` não envia. |

## Cuidados

- O `ErrorHandler` não coleta nada sozinho: URL, usuário e stack só vão se `mapear` os incluir. A mensagem do erro pode conter dado pessoal.
- Um erro que se repete em laço gera envios repetidos. Filtre em `mapear` e limite a taxa no backend.
- Se a aplicação já tem um `ErrorHandler` próprio, não use `provideZeroDLQErrorHandler`: injete `ZeroDLQNavegador` nele e chame `enviar`.
- O interceptor do `HttpClient` não atua aqui: o envio usa `fetch`. O JWT entra por `cabecalhos`.

## Exemplos

Em [exemplos/](exemplos/): configuração da aplicação e envio de dentro de um componente.

## Desenvolvimento

Compile o cliente de navegador antes. Os testes usam a injeção de dependência do Angular sobre o pacote compilado, sem rede e sem navegador (Node.js 22.22.3, 24.15 ou 26 em diante, exigência do Angular 22).

```sh
npm install
npm run build
npm test
npm run check
```

**Verificado:** build, testes e tipos no CI com Node.js 22.22.3, 24.15.0 e 26. Não verificado: uma aplicação Angular em navegador real.
