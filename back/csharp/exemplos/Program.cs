// Escolha o exemplo pelo nome: dotnet run -f net10.0 -- incluir-falha
// Defina antes:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
using Exemplos;
using ZeroDLQ;

var exemplos = new Dictionary<string, Func<ZeroDLQClient, Task>>
{
    ["incluir-falha"] = IncluirFalha.Rodar,
    ["capturar-no-job"] = CapturarNoJob.Rodar,
    ["consultar-e-detalhar"] = ConsultarEDetalhar.Rodar,
    ["alterar-status"] = api => AlterarStatus.Rodar(api, args.ElementAtOrDefault(1)),
    ["falhas-agrupadas"] = FalhasAgrupadas.Rodar,
    ["resumo-do-painel"] = ResumoDoPainel.Rodar,
    ["batimento"] = Batimento.Rodar,
    ["sistemas"] = ListarSistemas.Rodar,
};

if (!exemplos.TryGetValue(args.ElementAtOrDefault(0) ?? "", out var rodar))
{
    Console.Error.WriteLine("Exemplos: " + string.Join(", ", exemplos.Keys));
    return 1;
}

using var zerodlq = new ZeroDLQClient(
    Environment.GetEnvironmentVariable("ZERODLQ_URL") ?? "",
    Environment.GetEnvironmentVariable("ZERODLQ_CHAVE") ?? "");
await rodar(zerodlq);
return 0;
