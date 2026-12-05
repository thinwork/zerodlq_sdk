// Capturar a falha de um job sem perder o erro original se o registro também falhar.
using ZeroDLQ;

namespace Exemplos;

static class CapturarNoJob
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        const string linha = "1";
        try
        {
            await ProcessarLinha(linha);
        }
        catch (Exception original)
        {
            try
            {
                await zerodlq.IncluirFalhaAsync(new NovaFalha
                {
                    TipoOrigem = TipoOrigem.Job,
                    Origem = "job-exemplo",
                    IdOrigem = "execucao-000",
                    Mensagem = $"linha {linha}",
                    ErroClasse = original.GetType().Name,
                    ErroMensagem = original.Message,
                    StackTrace = original.StackTrace,
                });
            }
            catch (Exception falhaNoRegistro)
            {
                // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
                // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
                Console.Error.WriteLine($"não foi possível registrar no ZeroDLQ: {falhaNoRegistro.Message}");
            }
            throw; // o job continua falhando, com o erro original
        }
    }

    private static Task ProcessarLinha(string linha) =>
        throw new InvalidOperationException($"registro não encontrado na linha {linha}");
}
