// Registrar uma falha de um consumidor de fila.
import br.com.thinwork.zerodlq.FalhaIncluida;
import br.com.thinwork.zerodlq.NovaFalha;
import br.com.thinwork.zerodlq.TipoOrigem;

public class IncluirFalha {
    public static void main(String[] args) {
        NovaFalha falha = new NovaFalha();
        falha.tipo_origem = TipoOrigem.KAFKA;
        falha.origem = "exemplo.pedidos";
        falha.grupo = "grupo-exemplo";
        falha.particao = 0;
        falha.offset_origem = 1L;
        falha.chave = "PEDIDO-000";
        falha.mensagem = "{\"pedido\":\"PEDIDO-000\",\"cliente\":"
                + "{\"cpf\":\"000.000.000-00\",\"email\":\"cliente@exemplo.invalid\"}}";
        falha.erro_classe = "ErroDeValidacao";
        falha.erro_mensagem = "campo valor ausente";
        falha.tentativas = 3;
        falha.ocorrido_em = Exemplo.haDias(0);

        FalhaIncluida incluida = Exemplo.ZERODLQ.incluirFalha(falha);
        System.out.println(incluida.guid + " " + incluida.status);
    }
}
