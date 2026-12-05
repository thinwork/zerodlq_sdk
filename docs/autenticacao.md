# Autenticação

Toda chamada leva o cabeçalho:

```
Authorization: Bearer zdlq_xxxxxxxx...
```

```ts
const zerodlq = new ZeroDLQ({
  url: process.env.ZERODLQ_URL!,
  chave: process.env.ZERODLQ_CHAVE!,
});
```

## Tipos de chave

| Chave | Inclui | Consulta e altera status |
|---|---|---|
| De sistema | Falhas do próprio sistema | Só do próprio sistema |
| Do painel | Falhas com o sistema da chave | De todos os sistemas |

Para registrar falhas, use a chave de sistema. Um sistema pode ter mais de uma chave ativa, o que permite trocar sem parada.

## Cuidados

- **Nunca** coloque a chave em código de navegador, aplicativo móvel ou repositório.
- Use sempre HTTPS.
- Chave exposta deve ser revogada por quem administra a instalação.

Sem chave válida, qualquer endpoint responde `401 nao_autenticado`.
