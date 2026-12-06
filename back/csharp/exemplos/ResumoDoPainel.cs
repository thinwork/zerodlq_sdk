// Resumo dos últimos 7 dias, como um painel mostraria.
using ZeroDLQ;

namespace Exemplos;

static class ResumoDoPainel
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        var ate = DateTimeOffset.UtcNow;
        try
        {
            // Sistema é opcional; só vale para a chave do painel.
            var r = await zerodlq.ResumoAsync(new FiltrosResumo { De = ate.AddDays(-7), Ate = ate, Sistema = "sistema-exemplo" });

            Console.WriteLine($"{r.Total} falhas no período (antes: {r.TotalAnterior}), por {r.Intervalo}");
            foreach (var c in r.PorClasse)
                Console.WriteLine($"{c.Total} {c.ErroClasse}");
            Console.WriteLine($"{r.Abertas.Total} abertas, {r.Abertas.SemResponsavel} sem responsável");
            foreach (var i in r.Abertas.PorIdade)
                Console.WriteLine($"até {i.Faixa}: {i.S1} (status 1), {i.S2} (status 2)");
        }
        catch (ZeroDLQException e) when (e is { Status: 503, Erro: "consulta_pesada" })
        {
            Console.Error.WriteLine("Período grande demais: reduza-o ou filtre um sistema.");
        }
    }
}
