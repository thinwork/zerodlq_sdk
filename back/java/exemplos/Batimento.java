// Avisar a cada 5 minutos que o processo que captura as falhas está vivo.
// Rode dentro desse mesmo processo.
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

public class Batimento {
    public static void main(String[] args) {
        Executors.newSingleThreadScheduledExecutor().scheduleAtFixedRate(() -> {
            try {
                Exemplo.ZERODLQ.batimento();
            } catch (RuntimeException e) {
                System.err.println("batimento falhou: " + e.getMessage());
            }
        }, 0, 5, TimeUnit.MINUTES);
    }
}
