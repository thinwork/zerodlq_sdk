// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
using ZeroDLQ;

namespace Exemplos;

static class ConsultarEDetalhar
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        var ate = DateTimeOffset.UtcNow;
        var filtros = new FiltrosConsulta { De = ate.AddDays(-7), Ate = ate, Status = [Status.Aberto] };

        Guid? primeiro = null;
        await foreach (var falha in zerodlq.ConsultarTodasAsync(filtros))
        {
            primeiro ??= falha.Guid;
            Console.WriteLine($"{falha.Guid} {falha.Origem} {falha.ErroMensagem}");
        }

        if (primeiro is { } guid)
        {
            var detalhe = await zerodlq.DetalheAsync(guid);
            foreach (var h in detalhe.Historico)
                Console.WriteLine($"{h.AlteradoEm:O} {h.StatusAnterior} -> {h.StatusNovo} {h.Motivo}");
        }
    }
}
