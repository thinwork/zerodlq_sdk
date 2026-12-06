package br.com.thinwork.zerodlq;

/**
 * Filtros de {@link ZeroDLQ#resumo}. Esta rota não aceita {@code status} nem {@code limite}
 * (a API responde 400), por isso não há esses campos. Campos nulos ou vazios não são enviados.
 */
public class FiltrosResumo {
    /** Início do período (ISO 8601 com fuso), inclusivo. */
    public String de;
    /** Fim do período, exclusivo. */
    public String ate;
    public String tipo_origem;
    /** Só vale para a chave do painel. */
    public String sistema;

    public FiltrosResumo() {}

    public FiltrosResumo(String de, String ate) {
        this.de = de;
        this.ate = ate;
    }
}
