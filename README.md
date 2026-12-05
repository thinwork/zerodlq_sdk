# SDKs do ZeroDLQ

O ZeroDLQ registra e acompanha falhas de integração (dead letter queue): consumidores de fila, mensageria, APIs, SQL e jobs. Ele registra e acompanha; quem reprocessa é o sistema de origem.

Este repositório tem os clientes da API v1, o contrato e a documentação.

- [openapi.yaml](openapi.yaml): contrato da API, referência de todos os SDKs.
- [docs/](docs/visao-geral.md): visão geral, instalação, autenticação, uso e erros.

## Linguagens

| Lado | Linguagem | Situação |
|---|---|---|
| Servidor | [TypeScript / Node.js](back/typescript/) | Disponível |
| Servidor | Python | Planejado |
| Servidor | Java | Planejado |
| Servidor | C# | Planejado |
| Servidor | Go | Planejado |
| Servidor | PHP | Planejado |
| Navegador | JavaScript / TypeScript | Planejado |

O SDK de navegador não usará chave: enviará a falha a um endpoint do seu backend, que a repassa à API com o SDK de servidor.
