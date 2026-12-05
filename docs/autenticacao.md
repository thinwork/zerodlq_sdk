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

## No navegador

Os SDKs de navegador não usam chave. A falha vai para um endpoint do seu backend (relay), que valida o JWT do usuário do seu aplicativo e só então chama a API com a chave. A API v1 não aceita o JWT no lugar da chave. Veja o [fluxo e os exemplos com Supabase e Firebase](../README.md#jwt-no-navegador-chave-no-servidor) e [o que o relay precisa fazer](../front/javascript/README.md#o-que-o-seu-backend-relay-precisa-fazer).

Sem chave válida, qualquer endpoint responde `401 nao_autenticado`.

## Pós-quântico

O ZeroDLQ não tem autenticação pós-quântica nem “quântica”. A autenticação é a chave acima. A troca de chaves híbrida do TLS (X25519MLKEM768) depende do runtime e do servidor e não identifica quem chama. O que foi verificado, por linguagem, e os padrões (FIPS 203, 204, 205 e RFCs) estão no [README](../README.md#criptografia-pós-quântica-o-que-existe-hoje).
