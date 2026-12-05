# Visão geral

Os SDKs do ZeroDLQ são clientes finos da API v1: autenticam, enviam, consultam e traduzem os erros. Os diagramas de funcionamento estão no [README](../README.md#como-funciona).

## Como funciona

1. Seu sistema captura uma falha de integração.
2. O SDK a registra no ZeroDLQ, com a chave daquele sistema.
3. A equipe acompanha, agrupa por causa e decide o que fazer.
4. Quem reenvia é o seu sistema, que depois informa o novo status.

No navegador há um passo a mais: a falha vai para um endpoint do seu backend (relay), que a repassa à API com o SDK de servidor. A chave nunca vai para o navegador.

## Status

| Status | Afirma |
|---|---|
| 1 aberto | A falha existe e ninguém agiu ainda, ou o reenvio voltou a falhar. |
| 2 reprocessado | Houve reenvio. Ainda não se sabe se a operação de negócio terminou. |
| 3 fechado | A operação de negócio foi confirmada. |
| 4 cancelado | Decidiu-se não tratar (duplicata, teste, dado sem valor). |

Os status 3 e 4 são finais.

## SDKs e integrações

| SDK | Pasta | Situação |
|---|---|---|
| TypeScript / Node.js | [back/typescript](../back/typescript/) | Testes passando |
| Python e Django | [back/python](../back/python/) | Testes passando |
| C# / .NET | [back/csharp](../back/csharp/) | Testes passando |
| Go | [back/go](../back/go/) | Testes passando, sem versão com tag |
| PHP | [back/php](../back/php/) | Testes passando |
| Java | [back/java](../back/java/) | Testes passando com Maven (Java 11 e 21) |
| Rust e `zerodlq.dll` | [back/rust](../back/rust/) | Testado em Linux e Windows x64 (MSVC e GNU) |
| Free Pascal e Lazarus | [back/delphi](../back/delphi/) | Testes passando em Win64 |
| Delphi | [back/delphi](../back/delphi/) | **Não compilado nem testado** |
| JavaScript no navegador | [front/javascript](../front/javascript/) | Testes passando |
| Angular | [front/angular](../front/angular/) | Testes passando |
| Relay Supabase (exemplo) | [front/javascript/exemplos/supabase](../front/javascript/exemplos/supabase/) | Testado no Deno com ambiente simulado; não executado no Supabase |
| Laravel | [back/laravel](../back/laravel/) | Testes no Linux; não testado no Windows |
| FastAPI | [back/fastapi](../back/fastapi/) | Testes no Windows; não testado no Linux |
| Spring Boot | [back/spring-boot](../back/spring-boot/) | Testes no JDK 17; sem broker Kafka real |
| NestJS | [back/nestjs](../back/nestjs/) | Testes com Express e Fastify |
| Relay Firebase | [back/firebase](../back/firebase/) | Executado no emulador |

Nenhum pacote está publicado em registro e HTTPS contra um servidor real não foi verificado: veja [Estado e roteiro](../README.md#estado-e-roteiro).

## Próximos passos

[Instalação](instalacao.md) · [Autenticação](autenticacao.md) · [Uso](uso.md) · [Erros](erros.md) · [Métricas](metricas.md)
