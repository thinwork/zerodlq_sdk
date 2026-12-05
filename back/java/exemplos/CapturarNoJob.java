// Capturar a falha de um job sem perder o erro original se o registro também falhar.
import br.com.thinwork.zerodlq.NovaFalha;
import br.com.thinwork.zerodlq.TipoOrigem;
import java.io.PrintWriter;
import java.io.StringWriter;

public class CapturarNoJob {
    static void processarLinha(String linha) {
        throw new IllegalStateException("registro não encontrado na linha " + linha);
    }

    public static void main(String[] args) {
        String linha = "1";
        try {
            processarLinha(linha);
        } catch (RuntimeException original) {
            try {
                StringWriter pilha = new StringWriter();
                original.printStackTrace(new PrintWriter(pilha));

                NovaFalha falha = new NovaFalha();
                falha.tipo_origem = TipoOrigem.JOB;
                falha.origem = "job-exemplo";
                falha.id_origem = "execucao-000";
                falha.mensagem = "linha " + linha;
                falha.erro_classe = original.getClass().getName();
                falha.erro_mensagem = String.valueOf(original.getMessage());
                falha.stack_trace = pilha.toString();
                Exemplo.ZERODLQ.incluirFalha(falha);
            } catch (RuntimeException falhaNoRegistro) {
                // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
                // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
                System.err.println("não foi possível registrar no ZeroDLQ: " + falhaNoRegistro.getMessage());
            }
            throw original; // o job continua falhando, com o erro original
        }
    }
}
