// Registrar uma falha de um consumidor de fila.
using System.Text.Json;
using ZeroDLQ;

namespace Exemplos;

static class IncluirFalha
{
    public static async Task Rodar(ZeroDLQClient zerodlq)
    {
        var falha = await zerodlq.IncluirFalhaAsync(new NovaFalha
        {
            TipoOrigem = TipoOrigem.Kafka,
            Origem = "exemplo.pedidos",
            Grupo = "grupo-exemplo",
            Particao = 0,
            OffsetOrigem = 1,
            Chave = "PEDIDO-000",
            Mensagem = JsonSerializer.Serialize(new
            {
                pedido = "PEDIDO-000",
                cliente = new { cpf = "000.000.000-00", email = "cliente@exemplo.invalid" },
            }),
            ErroClasse = "ErroDeValidacao",
            ErroMensagem = "campo valor ausente",
            Tentativas = 3,
            OcorridoEm = DateTimeOffset.UtcNow,
        });

        Console.WriteLine($"{falha.Guid} {falha.Status}");
    }
}
