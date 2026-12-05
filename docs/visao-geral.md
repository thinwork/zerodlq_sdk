# Visão geral

Os SDKs do ZeroDLQ são clientes finos da API v1: autenticam, enviam, consultam e traduzem os erros.

## Como funciona

1. Seu sistema captura uma falha de integração.
2. O SDK a registra no ZeroDLQ, com a chave daquele sistema.
3. A equipe acompanha, agrupa por causa e decide o que fazer.
4. Quem reenvia é o seu sistema, que depois informa o novo status.

## Status

| Status | Afirma |
|---|---|
| 1 aberto | A falha existe e ninguém agiu ainda, ou o reenvio voltou a falhar. |
| 2 reprocessado | Houve reenvio. Ainda não se sabe se a operação de negócio terminou. |
| 3 fechado | A operação de negócio foi confirmada. |
| 4 cancelado | Decidiu-se não tratar (duplicata, teste, dado sem valor). |

Os status 3 e 4 são finais.

## SDKs

| Linguagem | Situação |
|---|---|
| TypeScript / Node.js | Disponível |
| Python, Java, C#, Go, PHP | Planejado |
| JavaScript no navegador | Planejado |

## Próximos passos

[Instalação](instalacao.md) · [Autenticação](autenticacao.md) · [Uso](uso.md) · [Erros](erros.md)
