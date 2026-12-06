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
| 503 | `consulta_pesada` | Só em `consultar`, `agrupadas` e `resumo`: a consulta passou de 5 s e foi cancelada. | Reduzir o período ou filtrar um sistema. Repetir a mesma chamada não ajuda. |

## Nos SDKs de servidor

| SDK | A API respondeu com erro | Rede, TLS ou timeout |
|---|---|---|
| TypeScript | `ZeroDLQError` | erro nativo do `fetch` |
| Python | `ZeroDLQError` | `OSError` (às vezes `http.client.HTTPException`) |
| Java | `ZeroDLQException` | `UncheckedIOException` |
| C# | `ZeroDLQException` | `HttpRequestException`, `TaskCanceledException` |
| Go | `*ErroAPI` | erro nativo de `net/http` |
| PHP | `ZeroDLQException` | `TransporteException` |
| Rust | `Erro::Api` | `Erro::Rede` |
| Free Pascal e Lazarus | `EZeroDLQ` | `EZeroDLQTransporte` |
| Delphi (não compilado) | `EZeroDLQ` | exceção nativa da RTL |

O erro da API traz status HTTP, `erro`, mensagem e `campos`. Resposta que não é a esperada, por exemplo uma página de proxy ou um redirecionamento, vira erro da API (`erro` igual a `interno` quando o corpo não é o JSON de erro).

URL, chave ou guid inválidos são recusados pelo próprio SDK, antes de qualquer requisição; o tipo da exceção está no README de cada pasta.

## No navegador

`enviar` nunca rejeita: devolve `true` ou `false`, e a opção `aoNaoEnviar` recebe o motivo. Só a construção do cliente com configuração insegura lança erro.

## Se o registro falhar

O registro no ZeroDLQ não pode fazer seu sistema perder a falha original: trate a exceção do SDK e mantenha o que você já faz hoje (log, fila de DLQ). Lembre que, depois de um timeout, a inclusão pode ter acontecido; reenviar cria um segundo registro.
