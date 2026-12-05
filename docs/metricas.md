# Métricas

Só números que podem ser refeitos a partir deste repositório. Não há aqui medida de desempenho, disponibilidade, uso ou downloads.

Base: commit `9d3f645` (`main`), 05/12/2026. Os comandos usam um shell POSIX (no Windows, Git Bash) e partem da raiz.

## Contagens

| Número | O que é | Como contar |
|---|---|---|
| 10 SDKs | Um por linguagem: 8 pastas em `back/` e 2 em `front/`. A DLL sai da pasta do Rust; relays e integrações não contam. | `ls back/{typescript,python,java,csharp,go,php,rust,delphi}/README.md front/{javascript,angular}/README.md \| wc -l` |
| 4 integrações com frameworks | Laravel, FastAPI, Spring Boot e NestJS. O Django vem no SDK Python e o relay Firebase não conta aqui. | `ls back/{laravel,fastapi,spring-boot,nestjs}/README.md \| wc -l` |
| 7 operações | `operationId` no contrato, em 6 caminhos. | `grep -c 'operationId:' openapi.yaml` e `grep -cE '^  /v1' openapi.yaml` |
| 8 métodos | Por SDK de servidor: as 7 operações e "todas as páginas". | tabela de métodos de cada README |
| 5 tipos de origem | Valores de `TipoOrigem`. | `openapi.yaml`, `components.schemas.TipoOrigem` |
| 4 status | Valores de `Status`. | `openapi.yaml`, `components.schemas.Status` |
| 8 códigos de erro | Valores de `erro`. | `openapi.yaml`, `components.schemas.Erro` |
| Limites e timeout | Tamanhos, janela, página; 10 s. | `openapi.yaml`; README de cada SDK para o timeout |

Dependências de produção: seção de dependências do manifesto de cada pasta (`package.json`, `pyproject.toml`, `.csproj`, `go.mod`, `composer.json`, `pom.xml`, `Cargo.toml`). Extensões do próprio runtime e dependências só de desenvolvimento não contam.

## Testes executados

Executados em 05/12/2026, no Windows 11, em cópias limpas; Go e Angular foram refeitos em `9d3f645`, e o código e os testes dos demais não mudaram desde a execução anterior. Todos passaram. São testes sem rede externa; **nenhum usa uma instalação real do ZeroDLQ**. As quantidades não se comparam entre linguagens, porque cada uma agrupa os casos de um jeito.

| SDK | Testes | Ambiente | Comando, na pasta do SDK |
|---|---|---|---|
| TypeScript | 13 | Node.js 26.12.1 | `npm install && npm run build && npm test` |
| Python | 24 | Python 3.14.10, Django 6.1.4 | `python -m unittest discover -s tests` (com o pacote e o extra `django` instalados) |
| C# | 37 | .NET SDK 11.0.100; os mesmos 37 em `net8.0` e `net10.0`, contados uma vez | `dotnet test` |
| Go | 15 | Go 1.27.4 | `go test -v ./...` |
| PHP | 16 | PHP 8.3.33 | `php test/client_test.php` |
| JavaScript (inclui o relay) | 18 | Node.js 26.12.1 | `npm install && npm run build && npm test` |
| Angular | 4 | Node.js 26.12.1 | `npm install && npm run build && npm test` (compile o JavaScript antes) |
| **Total** | **127** | | |

### Não executados nesta contagem

| SDK | O que existe | O que o README da pasta declara |
|---|---|---|
| Java | 13 métodos `@Test` (`grep -c '@Test' back/java/src/test/java/br/com/thinwork/zerodlq/ZeroDLQTest.java`) | `mvn verify` em Java 11 e 21, no CI |
| Rust | 19 funções `#[test]` (`grep -h '#\[test\]' back/rust/tests/*.rs back/rust/src/lib.rs back/rust/ffi/src/lib.rs \| wc -l`) | passaram em Linux x86_64 e Windows x64, MSVC e GNU (commit `0eb3352`) |
| Free Pascal e Lazarus | programa de testes próprio em `back/delphi/test` | passando em Win64 |
| Delphi | o mesmo código de testes | **não compilado nem testado** |
| Laravel, FastAPI, Spring Boot, NestJS e relay Firebase | testes próprios em cada pasta | o que cada README declara; não executados aqui |

## Integração contínua

O [`ci.yml`](../.github/workflows/ci.yml) roda a cada push e pull request, sem rede externa nos testes:

| Cobre | Versões |
|---|---|
| TypeScript e JavaScript | Node.js 22.18.0, 24 e 26 |
| Angular | Node.js 22.22.3, 24.15.0 e 26 |
| Python e Django | Python 3.11 a 3.14 |
| Go | 1.24.0 e a estável |
| Java (Maven) | 11 e 21 |
| .NET | 8 e 10, Linux e Windows |
| PHP | 8.2 a 8.5 |
| Rust e DLL | 1.100.1, Linux e Windows MSVC |
| Free Pascal e Lazarus | FPC 3.2.2, Windows x64 |
| Relay Supabase | Deno, com ambiente simulado |
| Empacotamento | ensaio; nada é publicado |

Em `9d3f645`, na `main`, os 25 jobs terminaram com sucesso (05/12/2026).

**Fora do CI:** Laravel, FastAPI, Spring Boot, NestJS, relay Firebase, Delphi e o alvo `gnu` do Rust.

## Comandos de instalação

Conferidos na mesma data, com projetos vazios fora do repositório.

| SDK | Resultado |
|---|---|
| TypeScript, JavaScript, Angular | `npm pack` gerou os três `.tgz`; instalação em projeto vazio funcionou. |
| Python | `pip install "./back/python[django]"` funcionou. |
| C# | `dotnet add reference` em um projeto novo funcionou; o projeto compilou. |
| Go | `go get ...@main` funcionou, buscando direto do GitHub (`GOPROXY=direct`); o caminho pelo proxy público do Go não foi testado. |
| PHP | instalação por repositório `path` com Composer funcionou. |
| Rust | a dependência `git` foi resolvida (`cargo generate-lockfile`); não compilada nesta conferência. |
| FastAPI | `pip install ./back/fastapi` em ambiente novo funcionou; o pacote importou. |
| NestJS | os dois `.tgz` instalados em projeto vazio, o SDK primeiro; o módulo importou. |
| Relay Firebase | `npm run sdk`, `npm install` e `npm run build` funcionaram; não publicado. |
| Laravel, Spring Boot | **não verificado** nesta conferência: PHP e Maven não disponíveis. |
| Java | **não verificado**: Maven não disponível. |
| DLL, Delphi, Free Pascal, Lazarus, relay Supabase | **não verificado** nesta conferência. |
