// Causas que mais se repetem nos últimos 30 dias.
import br.com.thinwork.zerodlq.FiltrosComuns;
import br.com.thinwork.zerodlq.Grupo;

public class FalhasAgrupadas {
    public static void main(String[] args) {
        FiltrosComuns filtros = new FiltrosComuns(Exemplo.haDias(30), Exemplo.haDias(0));
        filtros.limite = 10;
        for (Grupo g : Exemplo.ZERODLQ.agrupadas(filtros)) {
            System.out.println(g.total + " " + g.origem + " " + g.exemplo_erro_mensagem + " " + g.por_status);
        }
    }
}
