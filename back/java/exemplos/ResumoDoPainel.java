// Resumo dos últimos 7 dias, como um painel mostraria.
import br.com.thinwork.zerodlq.FiltrosResumo;
import br.com.thinwork.zerodlq.Resumo;
import br.com.thinwork.zerodlq.ZeroDLQException;

public class ResumoDoPainel {
    public static void main(String[] args) {
        FiltrosResumo filtros = new FiltrosResumo(Exemplo.haDias(7), Exemplo.haDias(0));
        filtros.sistema = "sistema-exemplo"; // opcional; só vale para a chave do painel
        try {
            Resumo r = Exemplo.ZERODLQ.resumo(filtros);
            System.out.println(r.total + " falhas no período (antes: " + r.total_anterior + "), por " + r.intervalo);
            for (Resumo.PorClasse c : r.por_classe) {
                System.out.println(c.total + " " + c.erro_classe);
            }
            System.out.println(r.abertas.total + " abertas, " + r.abertas.sem_responsavel + " sem responsável");
            for (Resumo.Idade i : r.abertas.por_idade) {
                System.out.println("até " + i.faixa + ": " + i.s1 + " (status 1), " + i.s2 + " (status 2)");
            }
        } catch (ZeroDLQException e) {
            if (e.status() == 503 && "consulta_pesada".equals(e.erro())) {
                System.err.println("Período grande demais: reduza-o ou filtre um sistema.");
                return;
            }
            throw e;
        }
    }
}
