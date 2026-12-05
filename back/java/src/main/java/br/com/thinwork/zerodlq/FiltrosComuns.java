package br.com.thinwork.zerodlq;

import java.util.List;

/** Filtros de período. Campos nulos ou vazios não são enviados. */
public class FiltrosComuns {
    /** Início do período (ISO 8601 com fuso), inclusivo. */
    public String de;
    /** Fim do período, exclusivo. Janela de até 31 dias. */
    public String ate;
    public List<Integer> status;
    public String tipo_origem;
    /** Só vale para a chave do painel. */
    public String sistema;
    /** 1 a 200, padrão 50. */
    public Integer limite;

    public FiltrosComuns() {}

    public FiltrosComuns(String de, String ate) {
        this.de = de;
        this.ate = ate;
    }
}
