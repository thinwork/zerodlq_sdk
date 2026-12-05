<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/banner-escuro.svg">
  <img alt="ZeroDLQ: falhas de integração registradas, agrupadas e acompanhadas" src="docs/img/banner-claro.svg" width="100%">
</picture>

<p align="center">
  <a href="#começo-rápido"><b>Começo rápido</b></a> ·
  <a href="#sdks">SDKs</a> ·
  <a href="#como-funciona">Como funciona</a> ·
  <a href="#segurança">Segurança</a> ·
  <a href="#números">Números</a> ·
  <a href="#roteiro">Roteiro</a> ·
  <a href="docs/visao-geral.md">Documentação</a>
</p>

O **ZeroDLQ**, da Thinwork, registra e acompanha falhas de integração (dead letter queue): consumidores de fila, mensageria, APIs, SQL e jobs. Ele registra e acompanha; **quem reprocessa é o sistema de origem**.

Este repositório tem os SDKs da [API HTTP v1](openapi.yaml), o contrato e a documentação. O servidor do ZeroDLQ não faz parte dele: para usar os SDKs é preciso uma instalação acessível por HTTPS e uma chave de API.

> [!IMPORTANT]
> **Estado atual: pré-lançamento.**
> - Nenhum pacote foi publicado em registro (npm, PyPI, NuGet, Maven Central, Packagist, crates.io). A instalação é a partir deste repositório.
> - **Nada foi testado contra uma instalação real do ZeroDLQ.** Os testes automatizados rodam sem rede externa.
> - **Delphi não foi compilado nem executado** (Free Pascal e Lazarus foram).
> - **Rust no alvo Windows MSVC não foi verificado.**
> - **A Edge Function do relay Supabase não foi executada** no Deno nem no Supabase.
> - **O `pom.xml` do Java não foi validado com Maven.**
> - Não há integração contínua (CI).

## O problema que ele resolve

Uma integração falha e a evidência fica espalhada entre logs, filas e a memória de quem estava de plantão. O ZeroDLQ dá a cada falha um registro com identificador, status e histórico.

| Pergunta de quem opera | Resposta do ZeroDLQ |
|---|---|
| O que falhou, e com qual conteúdo? | Registro com payload, headers, erro e stack trace. |
| É um problema ou mil? | Agrupamento das falhas por causa, com total e contagem por status. |
| Alguém já cuidou disto? | Quatro status com transições definidas. |
| O que foi feito da última vez? | Histórico de cada mudança, com o motivo. |
| Sem registros: está tudo bem ou a captura parou? | Batimento e data do último contato de cada sistema. |

Cinco tipos de origem, todos no mesmo contrato:

| `tipo_origem` | O que é `origem` | Obrigatório além do básico |
|---|---|---|
| `kafka` | tópico | `grupo`, `particao`, `offset_origem` |
| `mensageria` | fila ou exchange | nenhum |
| `api` | método e rota | `id_origem` (request id) |
| `sql` | tabela ou procedure | `id_origem` (chave da linha) |
| `job` | nome do job | `id_origem` (id da execução) |

## Como funciona

### Da falha ao acompanhamento

```mermaid
sequenceDiagram
    autonumber
    participant App as Sua aplicação
    participant SDK as SDK ZeroDLQ
    participant API as API ZeroDLQ v1
    participant Op as Quem acompanha
    App->>SDK: a integração falhou, incluir a falha
    SDK->>API: HTTPS com a chave do sistema
    API-->>SDK: 201 com guid e status 1
    SDK-->>App: guid
    Op->>API: consultar, agrupar, ver detalhe
    API-->>Op: falhas, causas e histórico
    App->>App: o sistema de origem reenvia
    App->>SDK: alterar status, com motivo
    SDK->>API: HTTPS com a chave do sistema
```

### Navegador: a chave nunca sai do seu backend

```mermaid
flowchart TB
    N["Navegador<br/>SDK JavaScript ou Angular"]
    R["Relay no SEU backend<br/>valida o JWT<br/>limita o envio<br/>filtra os campos"]
    A["API ZeroDLQ v1"]
    N -- "HTTPS + JWT do seu usuário" --> R
    R -- "HTTPS + chave zdlq_" --> A
```

O JWT é o do usuário do **seu** aplicativo e é validado pelo **seu** backend, que também limita tamanho e taxa e copia só os campos permitidos. A API v1 usa só a chave `zdlq_`.

### Ciclo de vida de uma falha

```mermaid
stateDiagram-v2
    state "1 aberto" as aberto
    state "2 reprocessado" as reprocessado
    state "3 fechado" as fechado
    state "4 cancelado" as cancelado
    [*] --> aberto : inclusão
    aberto --> reprocessado : houve reenvio
    aberto --> fechado
    aberto --> cancelado
    reprocessado --> aberto : voltou a falhar
    reprocessado --> fechado
    reprocessado --> cancelado
    fechado --> [*]
    cancelado --> [*]
```

**Fechado** afirma que a operação de negócio foi confirmada. **Cancelado**, que se decidiu não tratar. Os dois são finais, e toda mudança exige um `motivo`.

## Começo rápido

TypeScript e Node.js 18 ou superior. Gere o pacote a partir do repositório:

```sh
git clone https://github.com/thinwrok/zerodlq_sdk.git
cd zerodlq_sdk/back/typescript
npm install
npm run build
npm pack
```

No seu projeto:

```sh
npm install caminho/para/zerodlq-0.1.0.tgz
```

```ts
import { ZeroDLQ } from "zerodlq";

const zerodlq = new ZeroDLQ({
  url: process.env.ZERODLQ_URL!,     // https://zerodlq.exemplo.invalid
  chave: process.env.ZERODLQ_CHAVE!, // zdlq_xxxxxxxx...
});

const { guid } = await zerodlq.incluirFalha({
  tipo_origem: "job",
  origem: "job-exemplo",
  id_origem: "execucao-000",
  mensagem: "linha 1",
  erro_mensagem: "registro não encontrado",
});

// depois que o seu sistema reenviar
await zerodlq.alterarStatus(guid, {
  status: 2,
  motivo: "reenviado após correção",
});
```

Outra linguagem? Use a coluna **Começar** da tabela abaixo.

## SDKs

Os de servidor oferecem os mesmos oito métodos: as sete operações da API (incluir, alterar status, consultar, detalhe, agrupadas, batimento e sistemas) e a consulta de todas as páginas.

### Servidor

| SDK | Requisito | Dependências de produção | Situação | Começar |
|---|---|---|---|---|
| [TypeScript / Node.js](back/typescript/) | Node.js 18+ | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#typescript-e-nodejs) · [usar](docs/uso.md#typescript-e-nodejs) |
| [Python e Django](back/python/) | Python 3.11+, Django 5.2+ opcional | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#python) · [usar](docs/uso.md#python) |
| [C# / .NET](back/csharp/) | .NET 8 ou 10 ¹ | nenhuma | ✅ testes passando nos dois alvos | [instalar](docs/instalacao.md#c-e-net) · [usar](docs/uso.md#c-e-net) |
| [Go](back/go/) | Go 1.24+ | nenhuma | ✅ testes passando · sem versão com tag | [instalar](docs/instalacao.md#go) · [usar](docs/uso.md#go) |
| [PHP](back/php/) | PHP 8.2+ com `curl` e `json` | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#php) · [usar](docs/uso.md#php) |
| [Java](back/java/) | Java 11+ | Gson | ⚠️ testado com `javac`; `pom.xml` não validado com Maven | [instalar](docs/instalacao.md#java) · [usar](docs/uso.md#java) |
| [Rust](back/rust/) | testado com Rust 1.100.1 | ureq, rustls, aws-lc-rs, serde, serde_json | ⚠️ testes passaram em Linux e Windows GNU; **MSVC não verificado** | [instalar](docs/instalacao.md#rust) · [usar](docs/uso.md#rust) |
| [`zerodlq.dll`](back/rust/) (interface C) | Windows x64 | gerada do SDK Rust | ⚠️ você compila: não há binário publicado | [instalar](docs/instalacao.md#zerodlqdll) |
| [Free Pascal e Lazarus](back/delphi/) | FPC 3.2.2, Windows | nenhuma | ✅ testes passando em Win64 | [instalar](docs/instalacao.md#delphi-free-pascal-e-lazarus) · [usar](docs/uso.md#delphi-free-pascal-e-lazarus) |
| [Delphi](back/delphi/) | 10.4+ (não conferido) | nenhuma | ⛔ **não compilado nem testado** | [instalar](docs/instalacao.md#delphi-free-pascal-e-lazarus) |

¹ O suporte da Microsoft ao .NET 8 terminou em 10/11/2026; prefira o .NET 10.

### Navegador

| SDK | Requisito | Dependências de produção | Situação | Começar |
|---|---|---|---|---|
| [JavaScript / TypeScript](front/javascript/) | `fetch` e `AbortSignal.timeout` | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#javascript-no-navegador) · [usar](docs/uso.md#javascript-no-navegador) |
| [Angular](front/angular/) | Angular 22 | `@angular/core` e o SDK JavaScript | ✅ testes passando | [instalar](docs/instalacao.md#angular) · [usar](docs/uso.md#angular) |
| [Relay Supabase](front/javascript/exemplos/supabase/) (exemplo) | Supabase Edge Functions | `@supabase/server` | ⚠️ regras testadas em Node.js; **função não executada** | [instalar](docs/instalacao.md#relay-supabase) |

"Testes passando" quer dizer testes sem rede externa, nunca contra a API real. Onde e quantos: [docs/metricas.md](docs/metricas.md).

## Segurança

| Regra | O que os SDKs fazem |
|---|---|
| **Só HTTPS** | `http://` é aceito apenas para `localhost`, `127.0.0.1` e `[::1]`. No navegador também vale caminho relativo. Qualquer outra URL é erro já na construção do cliente. |
| **Chave fora do front** | Os SDKs de navegador não usam chave e recusam URL, cabeçalho ou corpo que contenha `zdlq_`. |
| **Sem redirecionamento** | Um 3xx não é seguido, para a credencial não ir a outro endereço. |
| **Chave protegida** | Os SDKs de servidor recusam chave com espaço, quebra de linha ou caractere de controle, sem repeti-la na mensagem. |
| **Transporte do runtime** | Nada de criptografia própria: o TLS é o da plataforma (no Rust, rustls com aws-lc-rs). Não fixam versão, cifra nem curva, e não há opção para desligar a validação do certificado. Quem substituir o transporte, onde o SDK permite, passa a responder por isso. |
| **Sem repetição automática** | A inclusão aceita duplicata; reenviar depois de um timeout cria um segundo registro. |

As linhas sobre o Delphi descrevem o código, que ainda não foi executado.

> **Dado pessoal:** envie o mínimo e mascare antes. A instalação pode mascarar campos sensíveis de nome conhecido, mas texto livre, base64, `erro_mensagem` e `stack_trace` não são mascarados. [Detalhes](docs/uso.md#dado-pessoal).

### Troca de chaves híbrida (X25519MLKEM768)

Ela depende do runtime de cada linguagem **e** de o servidor também oferecê-la. Diz respeito à troca de chaves, não aos certificados.

| Linguagem | O que se sabe | Como |
|---|---|---|
| Python | 3.14.10 com OpenSSL 3.5.9 oferece; 3.11.9 com OpenSSL 3.0.13 não. | verificado pelo ClientHello, Windows |
| PHP | Com libcurl 8.14.1 e OpenSSL 3.5.9, conectou a um servidor de teste que só aceitava o grupo. O PHP 8.3 para Windows testado vem com OpenSSL 3.0.21, anterior à 3.5. | verificado no Linux, PHP 8.2 a 8.5 |
| Rust | O cliente oferece o grupo como primeira opção (rustls 0.23.48). Nenhum handshake com servidor real. | verificado por teste, Linux e Windows GNU |
| Go | Oferecido por padrão a partir do Go 1.24. | [documentação oficial](https://go.dev/doc/go1.24) |
| Java | Padrão a partir do JDK 27, não testado nele. No Temurin 21.0.13 não está na lista. | [JEP 527](https://openjdk.org/jeps/527) e verificação no 21 |
| Node.js, .NET, navegadores, Free Pascal, Delphi | Não verificado. | |

## Números

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/numeros-escuro.svg">
  <img alt="10 SDKs, 7 operações na API, 5 tipos de origem, 4 status no ciclo, 125 testes executados" src="docs/img/numeros-claro.svg" width="100%">
</picture>

<sub>* 125 testes de TypeScript, Python, C#, Go, PHP, JavaScript e Angular, executados em 05/12/2026 no Windows 11. Java, Rust, Free Pascal e Delphi não entram na soma. Delphi conta como um dos 10 SDKs (pasta `back/delphi`), mesmo sem ter sido compilado. <a href="docs/metricas.md">Como cada número foi contado</a>.</sub>

| Limite do contrato | Valor |
|---|---|
| Corpo da requisição | 1 MB |
| `mensagem` (decodificada) · `stack_trace` · `headers` | 256 KB · 64 KB · 32 KB |
| `erro_mensagem`, `chave` | 4 KB |
| Janela de consulta | até 31 dias |
| Itens por página | 50 por padrão, até 200 |
| Timeout padrão dos SDKs | 10 s |

Acima do limite a API recusa; nada é truncado.

## Roteiro

O que ainda falta. Tudo aqui é **planejado**, sem data.

| Item | Situação |
|---|---|
| Testar os SDKs contra uma instalação real do ZeroDLQ | 🔜 Planejado |
| Compilar e testar no Delphi | 🔜 Planejado |
| Verificar o Rust e a DLL no alvo Windows MSVC | 🔜 Planejado |
| Executar a Edge Function no Deno e no Supabase | 🔜 Planejado |
| Validar o `pom.xml` com Maven | 🔜 Planejado |
| Integração contínua | 🔜 Planejado |
| Publicar os pacotes nos registros e criar versões com tag | 🔜 Planejado |

## Documentação

| Documento | Conteúdo |
|---|---|
| [Visão geral](docs/visao-geral.md) | Conceitos e status |
| [Instalação](docs/instalacao.md) | Passo a passo por linguagem |
| [Autenticação](docs/autenticacao.md) | Chaves e cuidados |
| [Uso](docs/uso.md) | Exemplos por linguagem e operações |
| [Erros](docs/erros.md) | Códigos e exceções |
| [Métricas](docs/metricas.md) | Como os números são contados |
| [openapi.yaml](openapi.yaml) | Contrato da API v1, fonte única |

## Licença

[Apache-2.0](LICENSE). Veja [NOTICE](NOTICE). Copyright 2026 Thinwork Tecnologia da Informação.
