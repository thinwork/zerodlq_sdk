// Avisar a cada 5 minutos que o processo que captura as falhas está vivo.
// Rode dentro desse mesmo processo.
using ZeroDLQ;

namespace Exemplos;

static class Batimento
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        using var relogio = new PeriodicTimer(TimeSpan.FromMinutes(5));
        do
        {
            try
            {
                await zerodlq.BatimentoAsync();
            }
            catch (Exception erro)
            {
                Console.Error.WriteLine($"batimento falhou: {erro.Message}");
            }
        }
        while (await relogio.WaitForNextTickAsync());
    }
}
