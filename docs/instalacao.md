# Instalação

[TypeScript](#typescript-e-nodejs) · [Python](#python) · [C#](#c-e-net) · [Go](#go) · [PHP](#php) · [Java](#java) · [Rust](#rust) · [DLL](#zerodlqdll) · [Delphi e Pascal](#delphi-free-pascal-e-lazarus) · [JavaScript](#javascript-no-navegador) · [Angular](#angular) · [Relay Supabase](#relay-supabase) · [Laravel](#laravel) · [FastAPI](#fastapi) · [Spring Boot](#spring-boot) · [NestJS](#nestjs) · [Relay Firebase](#relay-firebase)

## Requisitos

- Uma instalação do ZeroDLQ acessível por HTTPS.
- Uma chave de API do sistema que vai registrar as falhas.

**Nenhum pacote está publicado em registro.** Salvo em Go e Rust, que buscam direto do GitHub, comece clonando o repositório. Um pacote em registro com nome igual a um destes **não é deste projeto**: não instale pelo nome.

```sh
git clone https://github.com/thinwrok/zerodlq_sdk.git
cd zerodlq_sdk
```

Os caminhos abaixo partem da raiz do repositório. Quais comandos foram conferidos: [métricas](metricas.md#comandos-de-instalação).

## Configuração

Guarde o endereço e a chave fora do código, em variáveis de ambiente ou cofre de segredos:

```sh
ZERODLQ_URL=https://zerodlq.exemplo.invalid
ZERODLQ_CHAVE=zdlq_xxxxxxxx...
```

No PowerShell:

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
```

## TypeScript e Node.js

Node.js 22.18 ou superior. O pacote é ESM.

```sh
cd back/typescript
npm install
npm run build
npm pack
```

No seu projeto:

```sh
npm install caminho/para/zerodlq-0.1.0.tgz
```

[README](../back/typescript/README.md) · [exemplo de uso](uso.md#typescript-e-nodejs)

## Python

Python 3.11 ou superior.

```sh
pip install ./back/python            # só o cliente
pip install "./back/python[django]"  # cliente + Django 5.2 ou superior
```

[README](../back/python/README.md) · [exemplo de uso](uso.md#python)

## C# e .NET

Alvos `net8.0` e `net10.0`. O suporte da Microsoft ao .NET 8 terminou em 10/11/2026. No seu projeto, referencie o projeto do clone:

```sh
dotnet add reference caminho/para/zerodlq_sdk/back/csharp/src/ZeroDLQ/ZeroDLQ.csproj
```

> **Não use `dotnet add package ZeroDLQ`**, nem com `--source` apontando para um pacote gerado por você: uma restauração em outra máquina procuraria o nome no nuget.org, e o que estiver lá não é deste projeto.

[README](../back/csharp/README.md) · [exemplo de uso](uso.md#c-e-net)

## Go

Go 1.24 ou superior. Não há versão com tag; use a `main`:

```sh
go get github.com/thinwrok/zerodlq_sdk/back/go@main
```

[README](../back/go/README.md) · [exemplo de uso](uso.md#go)

## PHP

PHP 8.2 ou superior, com `curl` e `json`. No `composer.json` do seu projeto:

```json
{
    "repositories": [{ "type": "path", "url": "caminho/para/o/repositorio/back/php" }],
    "require": { "zerodlq/zerodlq": "*@dev" }
}
```

```sh
composer install
```

Sem Composer, faça `require` dos quatro arquivos de `src/`, como em [exemplos/_cliente.php](../back/php/exemplos/_cliente.php).

[README](../back/php/README.md) · [exemplo de uso](uso.md#php)

## Java

Java 11 ou superior, com Maven:

```sh
cd back/java
mvn install
```

No seu projeto:

```xml
<dependency>
  <groupId>br.com.thinwork</groupId>
  <artifactId>zerodlq</artifactId>
  <version>0.1.0</version>
</dependency>
```

O `mvn verify` roda no CI com Java 11 e 21. Sem Maven, veja o [README](../back/java/README.md#desenvolvimento).

[README](../back/java/README.md) · [exemplo de uso](uso.md#java)

## Rust

Testado com Rust 1.100.1. No Windows são necessárias as Build Tools do Visual Studio com a carga "Desenvolvimento para desktop com C++", incluindo o Windows SDK. No `Cargo.toml`:

```toml
[dependencies]
zerodlq = { git = "https://github.com/thinwrok/zerodlq_sdk" }
```

[README](../back/rust/README.md) · [exemplo de uso](uso.md#rust)

## zerodlq.dll

Interface C do SDK Rust, para Windows **x64**. Não há binário publicado: gere o seu.

```sh
cd back/rust
cargo build --release --workspace
```

Sai `target\release\zerodlq.dll`. Regras de memória e de threads em [include/zerodlq.h](../back/rust/include/zerodlq.h). Processo de 32 bits não carrega a DLL. Veja no [README](../back/rust/README.md#zerodlqdll) o que foi verificado em cada alvo.

## Delphi, Free Pascal e Lazarus

> ⚠️ **O caminho do Delphi não foi compilado nem executado.** Os testes foram feitos com Free Pascal 3.2.2 e Lazarus 4.8, Win64.

Não há pacote: é uma unit só.

- **Delphi** 10.4 ou superior (mínimo não conferido na documentação da Embarcadero): copie `back/delphi/src/ZeroDLQ.pas` para o projeto, ou inclua a pasta `src` no caminho de busca.
- **Free Pascal** (só Windows): inclua a pasta `src` no caminho de units (`-Fu`).
- **Lazarus:** em **Project > Project Options > Compiler Options > Paths > Other unit files**, inclua a pasta `src`.

[README](../back/delphi/README.md) · [exemplo de uso](uso.md#delphi-free-pascal-e-lazarus)

## JavaScript no navegador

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

> **Nunca instale `zerodlq-web` pelo nome** (`npm install zerodlq-web`): o que estiver no registro com esse nome não é deste projeto.

Você também precisa de um endpoint no seu backend: veja [o que o relay precisa fazer](../front/javascript/README.md#o-que-o-seu-backend-relay-precisa-fazer).

[README](../front/javascript/README.md) · [exemplo de uso](uso.md#javascript-no-navegador)

## Angular

Angular 22. Gere os dois pacotes:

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

**Nunca instale `zerodlq-web` ou `zerodlq-angular` pelo nome.**

[README](../front/angular/README.md) · [exemplo de uso](uso.md#angular)

## Relay Supabase

> No CI, a Edge Function roda no Deno com ambiente simulado. Ela **não foi executada** no ambiente local do Supabase nem em um projeto real. Teste no seu projeto antes de usar.

```sh
cp -r front/javascript/exemplos/supabase/functions/zerodlq-falhas SEU_PROJETO/supabase/functions/
cp back/typescript/src/index.ts SEU_PROJETO/supabase/functions/zerodlq-falhas/zerodlq.ts
```

Secrets, publicação e regras aplicadas: [README do relay](../front/javascript/exemplos/supabase/README.md).

## Laravel

Laravel 12 ou 13, PHP 8.2 ou superior (o 13 exige 8.3), com `curl`, `json` e `mbstring`. Declare **as duas** pastas no `composer.json` do seu projeto:

```json
{
    "repositories": [
        { "type": "path", "url": "caminho/para/o/repositorio/back/php" },
        { "type": "path", "url": "caminho/para/o/repositorio/back/laravel" }
    ],
    "require": {
        "zerodlq/zerodlq": "*@dev",
        "zerodlq/laravel": "*@dev"
    }
}
```

Depois rode o `composer update` indicado no [README](../back/laravel/README.md#instalação) · [exemplo de uso](uso.md#laravel)

## FastAPI

Python 3.11 ou superior, FastAPI 0.115 ou superior. Precisa do `git`: o SDK Python vem junto, direto deste repositório, num commit fixado.

```sh
pip install ./back/fastapi
```

Não passe `./back/python` no mesmo comando: o pip recusa as duas origens.

[README](../back/fastapi/README.md) · [exemplo de uso](uso.md#fastapi)

## Spring Boot

Spring Boot 3.5 ou 4.2, Java 17 ou superior. Instale o SDK Java primeiro:

```sh
mvn -f back/java/pom.xml install
mvn -f back/spring-boot/pom.xml install
```

Para aplicação em Spring Boot 3.5, acrescente `-Dspring-boot.version=3.5.16` ao segundo comando. No seu projeto:

```xml
<dependency>
  <groupId>br.com.thinwork</groupId>
  <artifactId>zerodlq-spring-boot-starter</artifactId>
  <version>0.1.0</version>
</dependency>
```

[README](../back/spring-boot/README.md) · [exemplo de uso](uso.md#spring-boot)

## NestJS

NestJS 11 ou 12, Node.js 22.12 ou superior. O pacote é ESM.

```sh
cd back/typescript
npm install && npm run build && npm pack
cd ../nestjs
npm install && npm run build && npm pack
```

No seu projeto, instale **primeiro o SDK** e depois o módulo:

```sh
npm install caminho/para/zerodlq-0.1.0.tgz
npm install caminho/para/zerodlq-nestjs-0.1.0.tgz
```

**Não rode `npm install zerodlq`:** um pacote com esse nome no registro público não é este SDK.

[README](../back/nestjs/README.md) · [exemplo de uso](uso.md#nestjs)

## Relay Firebase

Cloud Functions de 2ª geração, Node.js 22. Publicar exige o plano Blaze.

```sh
cd back/typescript
npm ci
npm run build

cd ../firebase/functions
npm run sdk
npm install
```

Parâmetros, secret e publicação: [README](../back/firebase/README.md#publicar) · [exemplo de uso](uso.md#relay-firebase)
