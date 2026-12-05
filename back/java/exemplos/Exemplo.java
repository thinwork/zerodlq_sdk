// Cliente usado pelos exemplos. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
import br.com.thinwork.zerodlq.ZeroDLQ;
import java.time.Instant;
import java.time.temporal.ChronoUnit;

final class Exemplo {
    static final ZeroDLQ ZERODLQ =
            new ZeroDLQ(System.getenv("ZERODLQ_URL"), System.getenv("ZERODLQ_CHAVE"));

    /** Agora, ou {@code dias} atrás, no formato aceito pela API. */
    static String haDias(int dias) {
        return Instant.now().minus(dias, ChronoUnit.DAYS).truncatedTo(ChronoUnit.SECONDS).toString();
    }
}
