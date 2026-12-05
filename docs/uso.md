# Uso

Exemplos em TypeScript. Os nomes dos campos são os mesmos em todas as linguagens.

## Registrar uma falha

```ts
const { guid } = await zerodlq.incluirFalha({
  tipo_origem: "kafka",
  origem: "exemplo.pedidos",
  grupo: "grupo-exemplo",
  particao: 0,
  offset_origem: 1,
  mensagem: JSON.stringify({ pedido: "PEDIDO-000" }),
  erro_mensagem: "campo valor ausente",
});
```

A inclusão aceita duplicata. Não repita a chamada automaticamente depois de um timeout.

Payload binário (Avro, Protobuf e similares) vai em base64, com `mensagem_base64: true`.

Sempre obrigatórios: `tipo_origem`, `origem`, `mensagem`, `erro_mensagem`.

| `tipo_origem` | `origem` | `grupo` | `particao` e `offset_origem` | `id_origem` |
|---|---|---|---|---|
| `kafka` | tópico | obrigatório | obrigatórios | opcional |
| `mensageria` | fila ou exchange | opcional | proibidos | opcional (message id) |
| `api` | método e rota | opcional | proibidos | obrigatório (request id) |
| `sql` | tabela ou procedure | opcional | proibidos | obrigatório (chave da linha) |
| `job` | nome do job | opcional | proibidos | obrigatório (id da execução) |

Campo proibido preenchido é rejeitado com `400`.

## Alterar o status

```ts
await zerodlq.alterarStatus(guid, {
  status: 2,
  motivo: "reenviado após correção do cadastro",
  usuario: "usuario.exemplo",
});
```

`motivo` é obrigatório (1 a 500 caracteres). Transições permitidas:

| De | Para |
|---|---|
| 1 aberto | 2, 3, 4 |
| 2 reprocessado | 1, 3, 4 |
| 3 fechado | nenhum |
| 4 cancelado | nenhum |

## Consultar

```ts
const periodo = { de: "2000-01-01T00:00:00Z", ate: "2000-01-31T00:00:00Z" };

for await (const falha of zerodlq.consultarTodas({ ...periodo, status: [1, 2] })) {
  console.log(falha.guid, falha.erro_mensagem);
}
```

O período tem no máximo 31 dias. A lista não traz `mensagem`, `headers` nem `stack_trace`; para isso use o detalhe:

```ts
const falha = await zerodlq.detalhe(guid);
```

## Apoio à decisão

```ts
const grupos = await zerodlq.agrupadas({ ...periodo, limite: 10 });
```

Cada grupo traz o total e a contagem por status. Para ver como casos iguais foram tratados, consulte com `assinatura: grupo.assinatura` e `status: [3, 4]` e abra o detalhe: o histórico tem o motivo.

## Batimento

Sem falhas, não há registros. O batimento distingue "sem falhas" de "captura parada":

```ts
await zerodlq.batimento(); // a cada 5 minutos, no processo que captura as falhas
const sistemas = await zerodlq.sistemas();
```

Qualquer chamada autenticada conta como contato, não só o batimento.

## Limites

| Item | Limite |
|---|---|
| Corpo da requisição | 1 MB |
| `mensagem` | 256 KB depois de decodificada |
| `headers` | 32 KB serializados |
| `stack_trace` | 64 KB |
| `erro_mensagem`, `chave` | 4 KB |

Acima do limite a API responde `413`; nada é truncado.

## Dado pessoal

Envie o mínimo necessário e mascare antes de enviar. A instalação pode mascarar campos sensíveis de nome conhecido em `mensagem` JSON ou XML e em `headers`, mas texto livre, base64, `erro_mensagem` e `stack_trace` não são mascarados. Se o mascaramento não conseguir interpretar o conteúdo (por exemplo, texto iniciado por `<` que não é XML válido), `mensagem` inteira é gravada como `***`.
