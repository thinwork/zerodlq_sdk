# Erros

## Formato

```json
{
  "erro": "validacao",
  "mensagem": "Campos inválidos.",
  "campos": [{ "campo": "particao", "problema": "obrigatório para tipo_origem kafka" }]
}
```

## Códigos

| HTTP | `erro` | Quando | O que fazer |
|---|---|---|---|
| 400 | `validacao` | Campo faltando, tipo errado, valor fora do domínio, campo desconhecido ou proibido, JSON malformado. | Corrigir a requisição; ver `campos`. |
| 401 | `nao_autenticado` | Sem cabeçalho, chave desconhecida ou revogada. | Conferir a chave. |
| 404 | `nao_encontrada` | GUID inexistente, removido pela retenção ou de outro sistema. | Conferir o GUID e a chave. |
| 409 | `transicao_invalida` | Mudança de status não permitida, inclusive para o status atual. | Ler o detalhe antes de tentar de novo. |
| 413 | `muito_grande` | Corpo ou campo acima do limite. | Reduzir o conteúdo. |
| 415 | `tipo_nao_suportado` | `Content-Type` diferente de `application/json`. | Enviar JSON. |
| 500 | `interno` | Qualquer outro erro. | Guardar a falha e investigar. |
| 503 | `indisponivel` | Serviço temporariamente indisponível. | Tentar mais tarde. |

## No SDK TypeScript

Resposta de erro vira `ZeroDLQError` (`status`, `erro`, `message`, `campos`). Resposta que não é JSON, por exemplo uma página de proxy, vira `erro: "interno"`. Falha de rede e timeout saem como o erro nativo do `fetch`.

## Se o registro falhar

O registro no ZeroDLQ não pode fazer seu sistema perder a falha original: trate a exceção do SDK e mantenha o que você já faz hoje (log, fila de DLQ). Lembre que, depois de um timeout, a inclusão pode ter acontecido; reenviar cria um segundo registro.
