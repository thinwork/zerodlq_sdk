# Uso

[Por linguagem](#registrar-uma-falha-por-linguagem) · [Integrações](#integrações-com-frameworks) · [Operações](#operações) · [Status](#alterar-o-status) · [Consultas](#consultar) · [Limites](#limites) · [Dado pessoal](#dado-pessoal)

## Registrar uma falha por linguagem

Todos usam os mesmos nomes de campo do contrato, na grafia de cada linguagem. Os trechos supõem `ZERODLQ_URL` e `ZERODLQ_CHAVE` no ambiente (veja [instalação](instalacao.md#configuração)).

### TypeScript e Node.js

```ts
import { ZeroDLQ } from "zerodlq";

const zerodlq = new ZeroDLQ({
  url: process.env.ZERODLQ_URL!,
  chave: process.env.ZERODLQ_CHAVE!,
});

const { guid } = await zerodlq.incluirFalha({
  tipo_origem: "job",
  origem: "job-exemplo",
  id_origem: "execucao-000",
  mensagem: "linha 1",
  erro_mensagem: "registro não encontrado",
});
```

### Python

```python
import os
from zerodlq import ZeroDLQ

zerodlq = ZeroDLQ(url=os.environ["ZERODLQ_URL"], chave=os.environ["ZERODLQ_CHAVE"])

guid = zerodlq.incluir_falha({
    "tipo_origem": "job",
    "origem": "job-exemplo",
    "id_origem": "execucao-000",
    "mensagem": "linha 1",
    "erro_mensagem": "registro não encontrado",
})["guid"]
```

Com Django há um middleware que registra exceções não tratadas: [README](../back/python/README.md#django).

### C# e .NET

```csharp
using ZeroDLQ;

using var zerodlq = new ZeroDLQClient(
    url: Environment.GetEnvironmentVariable("ZERODLQ_URL")!,
    chave: Environment.GetEnvironmentVariable("ZERODLQ_CHAVE")!);

var incluida = await zerodlq.IncluirFalhaAsync(new NovaFalha
{
    TipoOrigem = TipoOrigem.Job,
    Origem = "job-exemplo",
    IdOrigem = "execucao-000",
    Mensagem = "linha 1",
    ErroMensagem = "registro não encontrado",
});
```

### Go

```go
import zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"

cliente, err := zerodlq.Novo(zerodlq.Opcoes{
	URL:   os.Getenv("ZERODLQ_URL"),
	Chave: os.Getenv("ZERODLQ_CHAVE"),
})
if err != nil {
	log.Fatal(err)
}

falha, err := cliente.IncluirFalha(ctx, zerodlq.NovaFalha{
	TipoOrigem:   zerodlq.TipoJob,
	Origem:       "job-exemplo",
	IDOrigem:     "execucao-000",
	Mensagem:     "linha 1",
	ErroMensagem: "registro não encontrado",
})
```

### PHP

```php
use ZeroDLQ\ZeroDLQ;

require 'vendor/autoload.php';

$zerodlq = new ZeroDLQ(getenv('ZERODLQ_URL'), getenv('ZERODLQ_CHAVE'));

$falha = $zerodlq->incluirFalha([
    'tipo_origem' => 'job',
    'origem' => 'job-exemplo',
    'id_origem' => 'execucao-000',
    'mensagem' => 'linha 1',
    'erro_mensagem' => 'registro não encontrado',
]);
```

### Java

```java
import br.com.thinwork.zerodlq.NovaFalha;
import br.com.thinwork.zerodlq.TipoOrigem;
import br.com.thinwork.zerodlq.ZeroDLQ;

ZeroDLQ zerodlq = new ZeroDLQ(
        System.getenv("ZERODLQ_URL"),
        System.getenv("ZERODLQ_CHAVE"));

NovaFalha falha = new NovaFalha();
falha.tipo_origem = TipoOrigem.JOB;
falha.origem = "job-exemplo";
falha.id_origem = "execucao-000";
falha.mensagem = "linha 1";
falha.erro_mensagem = "registro não encontrado";

String guid = zerodlq.incluirFalha(falha).guid;
```

### Rust

```rust
use zerodlq::{NovaFalha, TipoOrigem, ZeroDLQ};

let api = ZeroDLQ::new(&std::env::var("ZERODLQ_URL")?, &std::env::var("ZERODLQ_CHAVE")?)?;

let mut falha = NovaFalha::new(TipoOrigem::Job, "job-exemplo", "linha 1", "registro não encontrado");
falha.id_origem = Some("execucao-000".into());
let incluida = api.incluir_falha(&falha)?;
```

### Delphi, Free Pascal e Lazarus

> O caminho do Delphi **não foi compilado**. O trecho abaixo é o de Delphi; para Free Pascal e Lazarus, que usam `fpjson`, veja o [README](../back/delphi/README.md#free-pascal).

```pascal
uses
  System.SysUtils, System.JSON, ZeroDLQ;

var
  Api: TZeroDLQ;
  Falha, Resposta: TJSONObject;
begin
  Api := TZeroDLQ.Create(
    GetEnvironmentVariable('ZERODLQ_URL'),
    GetEnvironmentVariable('ZERODLQ_CHAVE'));
  Falha := TJSONObject.Create;
  try
    Falha.AddPair('tipo_origem', 'job');
    Falha.AddPair('origem', 'job-exemplo');
    Falha.AddPair('id_origem', 'execucao-000');
    Falha.AddPair('mensagem', 'linha 1');
    Falha.AddPair('erro_mensagem', 'registro não encontrado');

    Resposta := Api.IncluirFalha(Falha);
    try
      Writeln(Resposta.Values['guid'].Value);
    finally
      Resposta.Free;
    end;
  finally
    Falha.Free;
    Api.Free;
  end;
end.
```

### JavaScript no navegador

Sem chave: a falha vai para o seu backend.

```ts
import { ZeroDLQNavegador } from "zerodlq-web";

const zerodlq = new ZeroDLQNavegador({
  url: "/api/falhas", // endpoint do SEU backend
  cabecalhos: async () => ({ Authorization: `Bearer ${await tokenDoUsuario()}` }),
});

await zerodlq.enviar({ mensagem: "pedido 000", erro_mensagem: "serviço indisponível" });
```

`enviar` nunca rejeita: devolve `true` ou `false`.

### Angular

```ts
import { ApplicationConfig, provideBrowserGlobalErrorListeners } from "@angular/core";
import { provideZeroDLQ, provideZeroDLQErrorHandler } from "zerodlq-angular";

export const appConfig: ApplicationConfig = {
  providers: [
    provideBrowserGlobalErrorListeners(),
    provideZeroDLQ({ url: "/api/falhas" }),
    provideZeroDLQErrorHandler((erro) => ({
      mensagem: "erro não tratado na tela",
      erro_mensagem: erro instanceof Error ? erro.message : String(erro),
    })),
  ],
};
```

Para mandar o JWT do usuário, veja o [README](../front/angular/README.md#configurar).

## Integrações com frameworks

Trechos mínimos; o que cada uma envia e deixa de enviar está no README da pasta. A mensagem do erro e o stack trace podem conter dado pessoal.

### Laravel

No `.env`, o registro automático vem desligado:

```ini
ZERODLQ_URL=https://zerodlq.exemplo.invalid
ZERODLQ_CHAVE=zdlq_xxxxxxxx
ZERODLQ_REGISTRAR_EXCECOES=true
ZERODLQ_REGISTRAR_JOBS=true
```

[README](../back/laravel/README.md)

### FastAPI

```python
from fastapi import FastAPI
from zerodlq_fastapi import ZeroDLQMiddleware, criar_cliente

app = FastAPI()
app.add_middleware(ZeroDLQMiddleware, cliente=criar_cliente())  # por último
```

[README](../back/fastapi/README.md)

### Spring Boot

```properties
zerodlq.url=${ZERODLQ_URL}
zerodlq.chave=${ZERODLQ_CHAVE}
zerodlq.web.habilitado=true
zerodlq.kafka.habilitado=true
```

Quem já tem um error handler do Kafka precisa envolver o próprio recoverer: [README](../back/spring-boot/README.md#kafka).

### NestJS

```ts
@Module({
  imports: [ZeroDLQModule.forRoot({ url: process.env.ZERODLQ_URL!, chave: process.env.ZERODLQ_CHAVE! })],
  providers: [{ provide: APP_FILTER, useClass: ZeroDLQExceptionFilter }], // opcional
})
export class AppModule {}
```

`ZeroDLQModule` e `ZeroDLQExceptionFilter` vêm de `zerodlq-nestjs`. [README](../back/nestjs/README.md)

### Relay Firebase

No navegador, com o SDK de front e o ID token do usuário:

```ts
const zerodlq = new ZeroDLQNavegador({
  url: "https://us-central1-SEU-PROJETO.cloudfunctions.net/zerodlqFalhas",
  cabecalhos: async () => ({ Authorization: `Bearer ${await getAuth().currentUser?.getIdToken()}` }),
});
```

[README](../back/firebase/README.md)

## Operações

| Operação | TypeScript, Java | Python, PHP ¹ | C# | Go, Delphi e Pascal | Rust |
|---|---|---|---|---|---|
| Incluir | `incluirFalha` | `incluir_falha` · `incluirFalha` | `IncluirFalhaAsync` | `IncluirFalha` | `incluir_falha` |
| Alterar status | `alterarStatus` | `alterar_status` · `alterarStatus` | `AlterarStatusAsync` | `AlterarStatus` | `alterar_status` |
| Consultar uma página | `consultar` | `consultar` | `ConsultarAsync` | `Consultar` | `consultar` |
| Todas as páginas | `consultarTodas` | `consultar_todas` · `consultarTodas` | `ConsultarTodasAsync` | `ConsultarTodas` | `consultar_todas` |
| Detalhe | `detalhe` | `detalhe` | `DetalheAsync` | `Detalhe` | `detalhe` |
| Agrupadas | `agrupadas` | `agrupadas` | `AgrupadasAsync` | `Agrupadas` | `agrupadas` |
| Resumo | `resumo` | `resumo` | `ResumoAsync` | `Resumo` | `resumo` |
| Batimento | `batimento` | `batimento` | `BatimentoAsync` | `Batimento` | `batimento` |
| Sistemas | `sistemas` | `sistemas` | `SistemasAsync` | `Sistemas` | `sistemas` |

¹ Onde há dois nomes, o primeiro é do Python e o segundo do PHP.

"Todas as páginas" é o SDK percorrendo o cursor; as demais correspondem às oito operações da API. Os exemplos a seguir são em TypeScript.

## Campos por tipo de origem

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

## Resumo para o painel

```ts
const resumo = await zerodlq.resumo({ ...periodo, sistema: "sistema-exemplo" });
```

Devolve, para o período, o total de chegadas e a série (`intervalo` `minuto`, `hora` ou `dia`, conforme a janela pedida), o total da janela anterior, a quebra por sistema, por classe de erro e por tipo de origem, e a situação atual das falhas abertas por idade. `de` e `ate` são obrigatórios; `sistema` e `tipo_origem` são opcionais; `status` e `limite` não existem nesta rota. Acima de 1 h a API arredonda a janela para horas cheias UTC e devolve a janela efetiva em `de` e `ate`.

Período grande demais pode dar `503` com `consulta_pesada`: reduza o período ou filtre um sistema. Repetir a mesma chamada não ajuda, e o SDK não repete ([erros](erros.md)).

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
