// Causas que mais se repetem nos últimos 30 dias.
using ZeroDLQ;

namespace Exemplos;

static class FalhasAgrupadas
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        var ate = DateTimeOffset.UtcNow;
        var grupos = await zerodlq.AgrupadasAsync(new FiltrosComuns { De = ate.AddDays(-30), Ate = ate, Limite = 10 });

        foreach (var grupo in grupos)
        {
            var porStatus = string.Join(' ', grupo.PorStatus.Select(p => $"{p.Key}={p.Value}"));
            Console.WriteLine($"{grupo.Total} {grupo.Origem} {grupo.ExemploErroMensagem} {porStatus}");
        }
    }
}
