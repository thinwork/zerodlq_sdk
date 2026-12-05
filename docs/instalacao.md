# Instalação

[TypeScript](#typescript-e-nodejs) · [Python](#python) · [C#](#c-e-net) · [Go](#go) · [PHP](#php) · [Java](#java) · [Rust](#rust) · [DLL](#zerodlqdll) · [Delphi e Pascal](#delphi-free-pascal-e-lazarus) · [JavaScript](#javascript-no-navegador) · [Angular](#angular) · [Relay](#relay-supabase)

## Requisitos

- Uma instalação do ZeroDLQ acessível por HTTPS.
- Uma chave de API do sistema que vai registrar as falhas.

**Nenhum pacote está publicado em registro.** Salvo em Go e Rust, que buscam direto do GitHub, comece clonando o repositório:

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

Node.js 18 ou superior. O pacote é ESM.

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

Alvos `net8.0` e `net10.0`. O suporte da Microsoft ao .NET 8 terminou em 10/11/2026.

```sh
cd back/csharp
dotnet pack src/ZeroDLQ -c Release -o artefatos
```

No seu projeto:

```sh
dotnet add package ZeroDLQ --version 0.1.0 --source caminho/para/artefatos
```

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

> O `pom.xml` ainda **não foi validado com Maven**. O código foi compilado e testado com `javac`; o caminho sem Maven está no [README](../back/java/README.md#desenvolvimento).

[README](../back/java/README.md) · [exemplo de uso](uso.md#java)

## Rust

Testado com Rust 1.100.1. No Windows são necessárias as Build Tools do Visual Studio com a carga "Desenvolvimento para desktop com C++", incluindo o Windows SDK. No `Cargo.toml`:

```toml
[dependencies]
zerodlq = { git = "https://github.com/thinwrok/zerodlq_sdk" }
```

> O alvo Windows MSVC **não foi verificado**.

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

No seu projeto, instale **os dois no mesmo comando**, para o npm não procurar `zerodlq-web` no registro:

```sh
npm install caminho/para/zerodlq-web-0.1.0.tgz caminho/para/zerodlq-angular-0.1.0.tgz
```

[README](../front/angular/README.md) · [exemplo de uso](uso.md#angular)

## Relay Supabase

> A Edge Function **não foi executada** no Deno, no ambiente local do Supabase nem em um projeto real. Teste no seu projeto antes de usar.

```sh
cp -r front/javascript/exemplos/supabase/functions/zerodlq-falhas SEU_PROJETO/supabase/functions/
cp back/typescript/src/index.ts SEU_PROJETO/supabase/functions/zerodlq-falhas/zerodlq.ts
```

Secrets, publicação e regras aplicadas: [README do relay](../front/javascript/exemplos/supabase/README.md).
