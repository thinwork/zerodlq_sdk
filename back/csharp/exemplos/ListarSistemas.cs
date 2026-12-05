// Último contato de cada sistema que a chave enxerga.
using ZeroDLQ;

namespace Exemplos;

static class ListarSistemas
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        foreach (var s in await zerodlq.SistemasAsync())
            Console.WriteLine($"{s.Sistema} {s.UltimoContatoEm:O}");
    }
}
