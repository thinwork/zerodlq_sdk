# ZeroDLQ para .NET (C#)

SDK de **servidor** da API v1 do ZeroDLQ. Alvos `net8.0` e `net10.0`, com `HttpClient` e `System.Text.Json`, sem dependências de pacotes.

> Não use em aplicativo distribuído (desktop, mobile, Blazor WebAssembly): a chave dá acesso aos dados do sistema e qualquer pessoa conseguiria extraí-la.

## Versões do .NET

O suporte da Microsoft ao **.NET 8 terminou em 10 de novembro de 2026** ([política de suporte](https://dotnet.microsoft.com/platform/support/policy/dotnet-core)). O alvo `net8.0` existe para quem ainda não migrou, mas esse runtime não recebe mais correções de segurança. Prefira o .NET 10.

## A DLL

`ZeroDLQ.dll` é um assembly gerenciado **AnyCPU**: o mesmo arquivo roda como 64 bits em um processo de 64 bits (x64 ou Arm64), que é o padrão em servidores. Em um processo de 32 bits, roda como 32 bits. Não há uma DLL por arquitetura.

Não é uma DLL nativa: só pode ser usada por código .NET.

## Instalação

O pacote ainda não está publicado no NuGet. Clone este repositório e referencie o projeto:

```sh
dotnet add reference caminho/para/zerodlq_sdk/back/csharp/src/ZeroDLQ/ZeroDLQ.csproj
```

> **Não use `dotnet add package ZeroDLQ`**, nem com `--source` apontando para um pacote gerado por você: uma restauração em outra máquina procuraria o nome no nuget.org, e enquanto não publicarmos o que estiver lá não é nosso.

## Começando

```csharp
using ZeroDLQ;

using var zerodlq = new ZeroDLQClient(
    url: Environment.GetEnvironmentVariable("ZERODLQ_URL")!,     // https://zerodlq.exemplo.invalid
    chave: Environment.GetEnvironmentVariable("ZERODLQ_CHAVE")!); // zdlq_xxxxxxxx...

var incluida = await zerodlq.IncluirFalhaAsync(new NovaFalha
{
    TipoOrigem = TipoOrigem.Job,
    Origem = "job-exemplo",
    IdOrigem = "execucao-000",
    Mensagem = "linha 1",
    ErroMensagem = "registro não encontrado",
});
```

Crie **um** cliente e reutilize-o (singleton); ele pode ser usado por várias tarefas ao mesmo tempo.

Cada propriedade corresponde ao campo do contrato (`openapi.yaml`) em `snake_case`: `OffsetOrigem` é `offset_origem`. Datas são `DateTimeOffset` e o `guid` é `Guid`.

| Método | Faz |
|---|---|
| `IncluirFalhaAsync(falha)` | Registra uma falha. |
| `AlterarStatusAsync(guid, mudanca)` | Altera somente o status. |
| `ConsultarAsync(filtros)` | Uma página do período. |
| `ConsultarTodasAsync(filtros)` | Percorre todas as páginas. |
| `DetalheAsync(guid)` | Payload, headers, stack trace e histórico. |
| `AgrupadasAsync(filtros)` | Causas que mais se repetem. |
| `ResumoAsync(filtros)` | Totais, série e falhas abertas, para um painel. |
| `BatimentoAsync()` | Avisa que o processo está vivo. |
| `SistemasAsync()` | Último contato de cada sistema. |

Todos aceitam um `CancellationToken`.

## Paginação

```csharp
var filtros = new FiltrosConsulta { De = de, Ate = ate, Status = [Status.Aberto] };

await foreach (var falha in zerodlq.ConsultarTodasAsync(filtros))
{
    Console.WriteLine(falha.Guid);
}
```

`De` e `Ate` são obrigatórios, com janela de até 31 dias.

## Resumo para o painel

```csharp
var resumo = await zerodlq.ResumoAsync(new FiltrosResumo { De = de, Ate = ate });   // Sistema e TipoOrigem são opcionais
Console.WriteLine($"{resumo.Intervalo} {resumo.Total} (antes: {resumo.TotalAnterior})");
Console.WriteLine($"{resumo.Abertas.Total} abertas, calculado em {resumo.Abertas.CalculadoEm}");
```

`De` e `Ate` são obrigatórios. `FiltrosResumo` não tem `Status` nem `Limite`: a rota não os aceita (400). `Intervalo` é `minuto`, `hora` ou `dia`, conforme a janela pedida, e `De`/`Ate` da resposta trazem a janela efetiva. `Abertas` ignora `De` e `Ate`, e `Abertas.CalculadoEm` é `null` até o primeiro cálculo.

Se a consulta for pesada demais, a API responde 503 com `Erro` igual a `consulta_pesada` (`ZeroDLQException`): reduza o período ou filtre um sistema. O SDK não repete a chamada, e repetir a mesma não ajuda.

## Erros

```csharp
try
{
    await zerodlq.IncluirFalhaAsync(falha);
}
catch (ZeroDLQException erro)
{
    Console.Error.WriteLine($"{erro.Status} {erro.Erro} {erro.Message}");
    foreach (var campo in erro.Campos) Console.Error.WriteLine($"{campo.Campo}: {campo.Problema}");
}
```

Rede e timeout não viram `ZeroDLQException`: saem como `HttpRequestException` e `TaskCanceledException`.

Códigos e significados em [docs/erros.md](https://github.com/thinwrok/zerodlq_sdk/blob/main/docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Tipos para requisições e respostas.
- Erro da API como `ZeroDLQException`.
- Paginação por cursor.
- Tempo máximo por requisição (terceiro argumento do construtor, padrão 10 s).

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

## Segurança de transporte

- Só `https://`. `http://` é aceito apenas para `localhost`, `127.0.0.1` e `[::1]`, e sem proxy.
- Redirecionamento não é seguido: um 3xx vira erro, e a chave não é reenviada a outro endereço.
- O proxy configurado no ambiente é usado nas chamadas `https://`.
- O SDK usa o TLS do runtime .NET e do sistema operacional. Não fixa versão, cifras nem curvas, e não oferece opção para desligar a validação do certificado.
- Troca de chaves híbrida pós-quântica: **não verificamos** a partir de que versão do .NET ou do sistema operacional ela é usada por padrão. Ela também depende de o servidor a oferecer.

Se o seu produto usa JWT, é o JWT do usuário do seu aplicativo: o front chama o seu backend, o backend valida o JWT e chama o ZeroDLQ com a chave. A chave não é substituída por JWT.

## Exemplos

Em [exemplos/](https://github.com/thinwrok/zerodlq_sdk/tree/main/back/csharp/exemplos), com dados fictícios.

```sh
cd back/csharp/exemplos
ZERODLQ_URL=https://zerodlq.exemplo.invalid ZERODLQ_CHAVE=zdlq_xxxxxxxx... dotnet run -f net10.0 -- incluir-falha
```

No PowerShell:

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
dotnet run -f net10.0 -- incluir-falha
```

Sem o nome do exemplo, o programa lista os disponíveis.

## Desenvolvimento

Requer o SDK do .NET 10 ou superior e os runtimes 8 e 10.

```sh
cd back/csharp
dotnet build   # biblioteca, testes e exemplos, nos dois alvos
dotnet test    # testes, sem rede
```

**Verificado:** os testes em .NET 8 e 10, em Linux e Windows, no CI; as oito operações contra uma instância de teste da API (.NET 10, Linux, HTTP local). Não verificado: HTTPS contra um servidor real.
