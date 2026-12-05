// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
import br.com.thinwork.zerodlq.Falha;
import br.com.thinwork.zerodlq.FiltrosConsulta;
import br.com.thinwork.zerodlq.Historico;
import br.com.thinwork.zerodlq.Status;
import java.util.List;

public class ConsultarEDetalhar {
    public static void main(String[] args) {
        FiltrosConsulta filtros = new FiltrosConsulta(Exemplo.haDias(7), Exemplo.haDias(0));
        filtros.status = List.of(Status.ABERTO);

        String primeiro = null;
        for (Falha falha : Exemplo.ZERODLQ.consultarTodas(filtros)) {
            if (primeiro == null) {
                primeiro = falha.guid;
            }
            System.out.println(falha.guid + " " + falha.origem + " " + falha.erro_mensagem);
        }

        if (primeiro != null) {
            for (Historico h : Exemplo.ZERODLQ.detalhe(primeiro).historico) {
                System.out.println(h.alterado_em + " " + h.status_anterior + " -> " + h.status_novo);
            }
        }
    }
}
