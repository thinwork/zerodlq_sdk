// Último contato de cada sistema que a chave enxerga.
import br.com.thinwork.zerodlq.Sistema;

public class Sistemas {
    public static void main(String[] args) {
        for (Sistema s : Exemplo.ZERODLQ.sistemas()) {
            System.out.println(s.sistema + " " + s.ultimo_contato_em);
        }
    }
}
