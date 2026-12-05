// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: AlterarStatus <guid>
import br.com.thinwork.zerodlq.MudancaStatus;
import br.com.thinwork.zerodlq.Status;
import br.com.thinwork.zerodlq.StatusAlterado;
import br.com.thinwork.zerodlq.ZeroDLQException;

public class AlterarStatus {
    public static void main(String[] args) {
        MudancaStatus mudanca = new MudancaStatus(Status.REPROCESSADO, "reenviado após correção do cadastro");
        mudanca.usuario = "usuario.exemplo";
        try {
            StatusAlterado r = Exemplo.ZERODLQ.alterarStatus(args.length > 0 ? args[0] : "", mudanca);
            System.out.println(r.status_anterior + " -> " + r.status);
        } catch (ZeroDLQException e) {
            if (!e.erro().equals("transicao_invalida")) {
                throw e;
            }
            System.out.println("a falha já está em um status que não permite essa mudança");
        }
    }
}
