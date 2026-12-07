<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/banner-escuro.svg">
  <img alt="ZeroDLQ: falhas de integração registradas, agrupadas e acompanhadas" src="docs/img/banner-claro.svg" width="100%">
</picture>

<p align="center">
  <b>Falhas de integração em um só lugar. Clareza para recuperar o fluxo.</b><br>
  Para SRE, suporte e sustentação de ambientes com muitos microsserviços.
</p>

<p align="center">
  <a href="mailto:contato@thinwork.com.br?subject=Diagn%C3%B3stico%20ZeroDLQ"><img alt="Pedir diagnóstico" src="https://img.shields.io/badge/Pedir_diagn%C3%B3stico-0969da?style=for-the-badge"></a>
  <a href="#começo-rápido"><img alt="Começo rápido" src="https://img.shields.io/badge/Come%C3%A7o_r%C3%A1pido-57606a?style=for-the-badge"></a>
</p>

<p align="center">
  <a href="#como-começar">Como começar</a> ·
  <a href="#sdks">SDKs</a> ·
  <a href="#como-funciona">Como funciona</a> ·
  <a href="#autenticação">Autenticação</a> ·
  <a href="docs/visao-geral.md">Documentação</a>
</p>

<p align="center">
  <a href="https://github.com/thinwork/zerodlq_sdk/actions/workflows/ci.yml"><img alt="CI na main" src="https://github.com/thinwork/zerodlq_sdk/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="openapi.yaml"><img alt="API v1" src="https://img.shields.io/badge/API-v1-blue"></a>
  <a href="LICENSE"><img alt="Licença Apache-2.0" src="https://img.shields.io/badge/licen%C3%A7a-Apache--2.0-blue"></a>
</p>

<p align="center">
  Um produto <a href="https://thinwork.com.br">Thinwork</a> ·
  <a href="https://zerodlq.com">zerodlq.com</a> ·
  <a href="mailto:contato@thinwork.com.br">contato@thinwork.com.br</a>
</p>

> [!IMPORTANT]
> **Estado dos SDKs:** nenhum pacote publicado em registro, e HTTPS contra um servidor real não foi verificado. Veja [Estado e roteiro](#estado-e-roteiro).

O **ZeroDLQ**, da Thinwork, registra e acompanha falhas de integração (dead letter queue): consumidores de fila, mensageria, APIs, SQL e jobs. Ele registra e acompanha; **quem reprocessa é o sistema de origem**.

Este repositório tem os SDKs da [API HTTP v1](openapi.yaml), o contrato e a documentação. O servidor do ZeroDLQ não faz parte dele: para usar os SDKs é preciso uma instalação acessível por HTTPS e uma chave de API.

## O problema que ele resolve

Uma integração falha e a evidência fica espalhada entre logs, filas e a memória de quem estava de plantão. O ZeroDLQ dá a cada falha um registro com identificador, status e histórico.

| Sem o ZeroDLQ | Com o ZeroDLQ |
|---|---|
| Tópicos de DLQ crescem sem dono nem prazo. | Cada falha vira um registro com payload, headers, erro, stack trace e status: dá para ver o que falhou e o que continua aberto. |
| Falhas de API, SQL e jobs ficam em logs e tabelas diferentes. | Um registro só, no mesmo contrato, para todas as origens. |
| É um problema ou mil? | Agrupamento por causa, com total e contagem por status. |
| Ninguém sabe o que foi decidido sobre a falha, nem por quê. | Histórico de cada mudança, com o motivo. |
| O payload com dado sensível circula em prints e chamados. | A consulta é num só lugar, e a instalação pode mascarar campos de nome conhecido ([texto livre não](docs/uso.md#dado-pessoal)). |
| Sem registros: está tudo bem ou a captura parou? | Batimento e data do último contato de cada sistema. |

Cinco tipos de origem, todos no mesmo contrato:

| `tipo_origem` | O que é `origem` | Obrigatório além do básico |
|---|---|---|
| `kafka` | tópico | `grupo`, `particao`, `offset_origem` |
| `mensageria` | fila ou exchange | nenhum |
| `api` | método e rota | `id_origem` (request id) |
| `sql` | tabela ou procedure | `id_origem` (chave da linha) |
| `job` | nome do job | `id_origem` (id da execução) |

## Como começar

O ZeroDLQ chega por consultoria e é *self-hosted*: roda no seu ambiente, e a Thinwork não recebe os registros de falha.

1. **Diagnóstico das suas DLQs:** onde as falhas ficam hoje, volume, donos e riscos de dados. [Pedir diagnóstico](mailto:contato@thinwork.com.br?subject=Diagn%C3%B3stico%20ZeroDLQ).
2. **Implantação no seu ambiente:** a Thinwork instala com o seu time e conecta as primeiras origens. É dessa instalação que vêm a URL e a chave de cada sistema.
3. **Integração e acompanhamento:** o seu código registra as falhas com um [SDK](#sdks) ([começo rápido](#começo-rápido)), e o painel é entregue ao seu time.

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

No navegador há um passo a mais, o relay no seu backend: veja [Autenticação](#autenticação).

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

TypeScript e Node.js 22.18 ou superior. Gere o pacote a partir do repositório:

```sh
git clone https://github.com/thinwork/zerodlq_sdk.git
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

Os de servidor oferecem os mesmos nove métodos: as oito operações da API (incluir, alterar status, consultar, detalhe, agrupadas, resumo, batimento e sistemas) e a consulta de todas as páginas.

### Servidor

| SDK | Requisito | Dependências de produção | Situação | Começar |
|---|---|---|---|---|
| [TypeScript / Node.js](back/typescript/) | Node.js 22.18+ | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#typescript-e-nodejs) · [usar](docs/uso.md#typescript-e-nodejs) |
| [Python e Django](back/python/) | Python 3.11+, Django 5.2+ opcional | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#python) · [usar](docs/uso.md#python) |
| [C# / .NET](back/csharp/) | .NET 8 ou 10 ¹ | nenhuma | ✅ testes passando nos dois alvos | [instalar](docs/instalacao.md#c-e-net) · [usar](docs/uso.md#c-e-net) |
| [Go](back/go/) | Go 1.24+ | nenhuma | ✅ testes passando · sem versão com tag | [instalar](docs/instalacao.md#go) · [usar](docs/uso.md#go) |
| [PHP](back/php/) | PHP 8.2+ com `curl` e `json` | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#php) · [usar](docs/uso.md#php) |
| [Java](back/java/) | Java 11+ | Gson | ✅ testes passando em Java 11 e 21, com Maven | [instalar](docs/instalacao.md#java) · [usar](docs/uso.md#java) |
| [Rust](back/rust/) | testado com Rust 1.100.1 | ureq, rustls, aws-lc-rs, serde, serde_json | ✅ testes passando em Linux e Windows (MSVC e GNU) | [instalar](docs/instalacao.md#rust) · [usar](docs/uso.md#rust) |
| [`zerodlq.dll`](back/rust/) (interface C) | Windows x64 | gerada do SDK Rust | ✅ chamada testada no Windows (MSVC e GNU) · você compila | [instalar](docs/instalacao.md#zerodlqdll) |
| [Free Pascal e Lazarus](back/delphi/) | FPC 3.2.2, Windows | nenhuma | ✅ testes passando em Win64 | [instalar](docs/instalacao.md#delphi-free-pascal-e-lazarus) · [usar](docs/uso.md#delphi-free-pascal-e-lazarus) |
| [Delphi](back/delphi/) | 10.4+ (não conferido) | nenhuma | ⛔ [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#delphi-free-pascal-e-lazarus) |

¹ O suporte da Microsoft ao .NET 8 terminou em 10/11/2026; prefira o .NET 10.

### Integrações com frameworks

Camadas sobre os SDKs de servidor. Por padrão, nenhuma envia corpo, cabeçalhos nem usuário; **a mensagem do erro e o stack trace podem conter dado pessoal**, e a API não os mascara. O Django já vem no SDK Python. **O CI ainda não cobre estas quatro integrações nem o relay Firebase**; os testes citados são os que cada README declara.

| Integração | Requisito | O que registra | Situação | Começar |
|---|---|---|---|---|
| [Laravel](back/laravel/) | Laravel 12 ou 13, PHP 8.2+ (o 13 exige 8.3) | exceções reportadas e jobs que falharam (desligado por padrão) | ✅ testes no Linux · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#laravel) · [usar](docs/uso.md#laravel) |
| [FastAPI](back/fastapi/) | Python 3.11+, FastAPI 0.115+ | exceção não tratada da requisição | ✅ testes no Windows · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#fastapi) · [usar](docs/uso.md#fastapi) |
| [Spring Boot](back/spring-boot/) | Spring Boot 3.5 ² ou 4.2, Java 17+ | exceção web não tratada e registro Kafka com tentativas esgotadas (desligado por padrão) | ✅ testes no JDK 17 · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#spring-boot) · [usar](docs/uso.md#spring-boot) |
| [NestJS](back/nestjs/) | NestJS 11 ou 12, Node.js 22.12+ (o SDK TypeScript pede 22.18+) | exceções que viram 5xx, por um filtro opcional | ✅ testes com Express e Fastify · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#nestjs) · [usar](docs/uso.md#nestjs) |

² Segundo o README da pasta, o suporte de código aberto da linha 3.5 terminou em 30/06/2026.

### Navegador

| SDK | Requisito | Dependências de produção | Situação | Começar |
|---|---|---|---|---|
| [JavaScript / TypeScript](front/javascript/) | `fetch` e `AbortSignal.timeout` | nenhuma | ✅ testes passando | [instalar](docs/instalacao.md#javascript-no-navegador) · [usar](docs/uso.md#javascript-no-navegador) |
| [Angular](front/angular/) | Angular 22 | `@angular/core` e o SDK JavaScript | ✅ testes passando | [instalar](docs/instalacao.md#angular) · [usar](docs/uso.md#angular) |
| [Relay Supabase](front/javascript/exemplos/supabase/) (exemplo) | Supabase Edge Functions | `@supabase/server` | ⚠️ testado em Node.js e no Deno simulado · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#relay-supabase) |
| [Relay Firebase](back/firebase/) | Cloud Functions (2ª geração), Node.js 22 | `firebase-admin`, `firebase-functions` e o SDK TypeScript | ⚠️ executado no emulador · [ver estado](#estado-e-roteiro) | [instalar](docs/instalacao.md#relay-firebase) · [usar](docs/uso.md#relay-firebase) |

"Testes passando" quer dizer testes sem rede externa ([estado](#estado-e-roteiro)). Onde e quantos: [docs/metricas.md](docs/metricas.md).

## Autenticação

| Trecho | Credencial | Quem valida |
|---|---|---|
| Seu servidor → API ZeroDLQ | chave do sistema, em `Authorization: Bearer zdlq_xxxxxxxx...` | a API |
| Navegador do seu usuário → **seu** backend (relay) | o JWT do usuário do **seu** aplicativo | o seu backend |

**A API v1 não aceita JWT.** A chave fica no servidor; o navegador nunca a vê. Tipos de chave e cuidados: [docs/autenticacao.md](docs/autenticacao.md).

### JWT no navegador, chave no servidor

```mermaid
sequenceDiagram
    autonumber
    participant N as Navegador
    participant P as Supabase ou Firebase Auth
    participant R as Relay no SEU backend
    participant A as API ZeroDLQ v1
    N->>P: login no seu aplicativo
    P-->>N: JWT do usuário
    N->>R: falha, com Bearer JWT
    R->>R: valida o JWT, limita tamanho e taxa, filtra campos
    alt sem JWT válido
        R-->>N: 401
    else aceito
        R->>A: inclusão, com Bearer zdlq_
        A-->>R: 201 com guid
        R-->>N: inclusão aceita
    end
```

O relay copia só os campos permitidos e fixa `tipo_origem` e `origem` no servidor. **Quem consegue um token do seu projeto pode registrar falhas:** com cadastro aberto ou login anônimo ligados, restrinja mais.

<details>
<summary><b>Supabase</b>: Edge Function de exemplo</summary>

No navegador:

```ts
const zerodlq = new ZeroDLQNavegador({
  url: "https://SEU-PROJETO.supabase.co/functions/v1/zerodlq-falhas",
  cabecalhos: async () => {
    const { data } = await supabase.auth.getSession();
    return { Authorization: `Bearer ${data.session?.access_token}` };
  },
});
```

Na função, trecho de [index.ts](front/javascript/exemplos/supabase/functions/zerodlq-falhas/index.ts):

```ts
const autenticado = withSupabase({ auth: "user", cors: "disabled" }, async (req, ctx) => {
  const usuario = ctx.userClaims;
  if (!usuario?.id || usuario.role !== "authenticated") return responder(401, "faça login");
  return relay.incluir(req, usuario.id);
});
```

A função roda no CI com Deno e ambiente simulado; **não foi executada** no Supabase. [README](front/javascript/exemplos/supabase/README.md).
</details>

<details>
<summary><b>Firebase</b>: Cloud Function de 2ª geração</summary>

No navegador:

```ts
const zerodlq = new ZeroDLQNavegador({
  url: "https://us-central1-SEU-PROJETO.cloudfunctions.net/zerodlqFalhas",
  cabecalhos: async () => ({ Authorization: `Bearer ${await getAuth().currentUser?.getIdToken()}` }),
});
```

Na função, trecho de [index.ts](back/firebase/functions/src/index.ts):

```ts
registrador: new ZeroDLQ({ url: URL_API.value(), chave: CHAVE.value() }), // chave no Secret Manager
verificarToken: (idToken) => getAuth().verifyIdToken(idToken),
```

App Check é opcional. A revogação do token não é consultada. Executado no emulador, não em projeto real. [README](back/firebase/README.md).
</details>

Nos dois casos, `ZeroDLQNavegador` vem do pacote `zerodlq-web`: [gere o arquivo](docs/instalacao.md#javascript-no-navegador) e instale-o, nunca pelo nome.

Outro backend também serve: veja [o que o relay precisa fazer](front/javascript/README.md#o-que-o-seu-backend-relay-precisa-fazer).

### Criptografia pós-quântica: o que existe hoje

> [!NOTE]
> O ZeroDLQ **não tem autenticação pós-quântica nem “quântica”**. A API autentica com a chave `zdlq_`. O que pode ser pós-quântico hoje é a troca de chaves do TLS, que é outra coisa: não identifica quem chama.

| | Troca de chaves do TLS | Assinaturas |
|---|---|---|
| Protege | a confidencialidade do tráfego | a autenticidade: quem assinou |
| Padrões do NIST | ML-KEM, [FIPS 203](https://csrc.nist.gov/pubs/fips/203/final) | ML-DSA, [FIPS 204](https://csrc.nist.gov/pubs/fips/204/final); SLH-DSA, [FIPS 205](https://csrc.nist.gov/pubs/fips/205/final) |
| No IETF | X25519MLKEM768 (híbrido), [RFC 10024](https://www.rfc-editor.org/rfc/rfc10024) | ML-DSA em JOSE, e portanto JWT: [RFC 9964](https://www.rfc-editor.org/rfc/rfc9964). SLH-DSA em JOSE: [rascunho](https://datatracker.ietf.org/doc/draft-ietf-cose-sphincs-plus/). ML-DSA no TLS: [rascunho](https://datatracker.ietf.org/doc/draft-ietf-tls-mldsa/) |
| No ZeroDLQ | vem do runtime e **só vale se o servidor também oferecer** | **não usadas**; são padrões em acompanhamento, sem data nem recurso prometido |

<sub>Situação no IETF consultada em 05/12/2026. A existência de uma RFC não significa que o seu provedor de login ou a sua biblioteca de JWT já a suportem; os exemplos de relay não foram testados com ML-DSA.</sub>

#### Troca de chaves por linguagem

Só o que cada README declara ter verificado. Confira também se a sua instalação do ZeroDLQ oferece o grupo.

| Linguagem | O que se sabe | Como |
|---|---|---|
| Python | 3.14.10 com OpenSSL 3.5.9 oferece; 3.11.9 com OpenSSL 3.0.13 não. | verificado pelo ClientHello, Windows |
| PHP | Com libcurl 8.14.1 e OpenSSL 3.5.9, conectou a um servidor de teste que só aceitava o grupo. O PHP 8.3 para Windows testado vem com OpenSSL 3.0.21, anterior à 3.5. | verificado no Linux, PHP 8.2 a 8.5 |
| Rust | O cliente oferece o grupo como primeira opção (rustls 0.23.48). Nenhum handshake com servidor real. | verificado por teste, Linux e Windows (MSVC e GNU) |
| Go | Oferecido por padrão a partir do Go 1.24. | [documentação oficial](https://go.dev/doc/go1.24) |
| Java | Padrão a partir do JDK 27, não testado nele. No Temurin 21.0.13 não está na lista. | [JEP 527](https://openjdk.org/jeps/527) e verificação no 21 |
| Node.js, .NET, navegadores, Free Pascal, Delphi | Não verificado. | |
| Integrações | Usam o transporte do SDK de base (PHP, Python, Java ou TypeScript). Nada além disso foi verificado. | |

## Segurança

| Regra | O que os SDKs fazem |
|---|---|
| **Só HTTPS** | `http://` é aceito apenas para `localhost`, `127.0.0.1` e `[::1]`. No navegador também vale caminho relativo. Qualquer outra URL é erro já na construção do cliente. |
| **Chave fora do front** | Os SDKs de navegador não usam chave e recusam URL, cabeçalho ou corpo que contenha `zdlq_`. |
| **Sem redirecionamento** | Um 3xx não é seguido, para a credencial não ir a outro endereço. |
| **Chave protegida** | Os SDKs de servidor recusam chave com espaço, quebra de linha ou caractere de controle, sem repeti-la na mensagem. |
| **Transporte do runtime** | Nada de criptografia própria: o TLS é o da plataforma (no Rust, rustls com aws-lc-rs). Não fixam versão, cifra nem curva, e não há opção para desligar a validação do certificado. Quem substituir o transporte, onde o SDK permite, passa a responder por isso. |
| **Sem repetição automática** | A inclusão aceita duplicata; reenviar depois de um timeout cria um segundo registro. |

JWT e troca de chaves híbrida do TLS (X25519MLKEM768): [Autenticação](#autenticação).

> **Dado pessoal:** envie o mínimo e mascare antes. A instalação pode mascarar campos sensíveis de nome conhecido, mas texto livre, base64, `erro_mensagem` e `stack_trace` não são mascarados. [Detalhes](docs/uso.md#dado-pessoal).

## Números

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/img/numeros-escuro.svg">
  <img alt="10 SDKs, 4 integrações com frameworks, 7 operações na API, 5 tipos de origem, 4 status no ciclo, 127 testes executados" src="docs/img/numeros-claro.svg" width="100%">
</picture>

<sub>* 127 testes de TypeScript, Python, C#, Go, PHP, JavaScript e Angular, executados em 05/12/2026 no Windows 11. Java, Rust, Free Pascal, Delphi e as integrações não entram na soma. Delphi conta como um dos 10 SDKs (pasta `back/delphi`; veja o [estado](#estado-e-roteiro)). <a href="docs/metricas.md">Como cada número foi contado</a>.</sub>

| Limite do contrato | Valor |
|---|---|
| Corpo da requisição | 1 MB |
| `mensagem` (decodificada) · `stack_trace` · `headers` | 256 KB · 64 KB · 32 KB |
| `erro_mensagem`, `chave` | 4 KB |
| Janela de consulta | até 31 dias |
| Itens por página | 50 por padrão, até 200 |
| Timeout padrão dos SDKs | 10 s |

Acima do limite a API recusa; nada é truncado.

## Estado e roteiro

**Estado dos SDKs.** Leia a tabela antes de usar. Os próximos passos são **planejados**, sem data.

<!-- Única tabela de ressalvas do README: ao verificar um item, altere ou remova a linha (e confira o aviso do topo). -->

| Assunto | Hoje | Próximo passo |
|---|---|---|
| API real | TypeScript, Python, C#, Go, Java, PHP e Rust passaram as oito operações contra uma **instância de teste** da API, por HTTP local, e o envio pelo `relay.ts` chegou a ela. A operação `resumo` foi exercitada na mesma instância por TypeScript, Python, C#, Go, Java (Java 21, Linux), PHP, Rust e pela DLL no Windows; Delphi só tem testes sem rede, e o erro `consulta_pesada` não foi provocado. **HTTPS contra um servidor real não foi verificado.** O middleware Django, Angular, Free Pascal, Delphi, a DLL no Windows (fora do `resumo`) e as integrações com frameworks não foram testados contra a API. | 🔜 Testar com HTTPS e cobrir o restante |
| Pacotes | Nada publicado em registro (npm, PyPI, NuGet, Maven Central, Packagist, crates.io) e não há versão com tag. A instalação é a partir deste repositório; a DLL você mesmo compila. Um pacote em registro com nome igual a um destes **não é deste projeto**. | 🔜 Publicar e criar versões |
| Integração contínua | O [CI](.github/workflows/ci.yml) roda testes sem rede externa dos SDKs e do relay Supabase e ensaia o empacotamento. **Não cobre Laravel, FastAPI, Spring Boot, NestJS, o relay Firebase nem o Delphi**; o alvo `gnu` do Rust também fica fora. | 🔜 Ampliar a cobertura |
| Delphi | **Não compilado nem executado** (Free Pascal e Lazarus foram). O que esta página diz sobre ele descreve o código. | 🔜 Compilar e testar |
| Navegador | JavaScript e Angular **não foram testados em navegador real**. | 🔜 Testar |
| Relay Supabase | No CI, a entrada passa em `deno check` e roda no Deno com ambiente simulado; **não foi executada** no ambiente local do Supabase nem em um projeto real. | 🔜 Executar |
| Relay Firebase | Executado no emulador; publicação em projeto real, Secret Manager, ID token de produção e App Check real **não verificados**. | 🔜 Verificar |
| Laravel | Testado no Linux; Windows, Octane, Horizon e filas em Redis ou SQS **não testados**. | 🔜 Testar |
| FastAPI | Testado no Windows; Linux, macOS, Python 3.12 e 3.13 e vários workers **não testados**. | 🔜 Testar |
| Spring Boot | Testado no JDK 17; broker Kafka real, requisições assíncronas, listeners em lote, `@RetryableTopic` e transações Kafka **não testados**. | 🔜 Testar |
| NestJS | Testado em HTTP; GraphQL e outros contextos **não testados**. | 🔜 Testar |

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

## Sobre a Thinwork

A **Thinwork Tecnologia da Informação**, de São Paulo, atua com engenharia de software, dados e infraestrutura: consultoria e implementação de soluções, com atenção às conexões entre sistemas, dados e ambientes. O ZeroDLQ é um produto Thinwork.

| Frente | Atuação |
|---|---|
| **Software** | Desenvolvimento e evolução de aplicações corporativas, integração de sistemas e soluções financeiras. |
| **Dados** | Integração, movimentação e reconciliação de dados entre sistemas. |
| **Infraestrutura** | Ambientes locais, híbridos e em nuvem; DevOps, automação, virtualização e observabilidade. |

**Como o ZeroDLQ chega até você:** por consultoria; veja [Como começar](#como-começar).

| Para | Onde |
|---|---|
| Pedir diagnóstico ou demonstração | [contato@thinwork.com.br](mailto:contato@thinwork.com.br) |
| Conhecer o produto | [zerodlq.com](https://zerodlq.com) |
| Conhecer a empresa | [thinwork.com.br](https://thinwork.com.br) |
| Acompanhar | [LinkedIn](https://www.linkedin.com/company/thinwork-tecnologia) |

## Licença

[Apache-2.0](LICENSE). Veja [NOTICE](NOTICE). Copyright 2026 Thinwork Tecnologia da Informação.
