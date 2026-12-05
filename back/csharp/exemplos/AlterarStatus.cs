// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: dotnet run -f net10.0 -- alterar-status <guid>
using ZeroDLQ;

namespace Exemplos;

static class AlterarStatus
{
    public static async Task Rodar(ZeroDLQClient zerodlq, string? argumento)
    {
        if (!Guid.TryParse(argumento, out var guid))
        {
            Console.Error.WriteLine("informe o guid da falha");
            return;
        }

        try
        {
            var r = await zerodlq.AlterarStatusAsync(guid, new MudancaStatus
            {
                Status = Status.Reprocessado,
                Motivo = "reenviado após correção do cadastro",
                Usuario = "usuario.exemplo",
            });
            Console.WriteLine($"{r.StatusAnterior} -> {r.Status}");
        }
        catch (ZeroDLQException erro) when (erro.Erro == "transicao_invalida")
        {
            Console.WriteLine("a falha já está em um status que não permite essa mudança");
        }
    }
}
