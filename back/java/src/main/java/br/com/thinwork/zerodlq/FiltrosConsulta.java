package br.com.thinwork.zerodlq;

public class FiltrosConsulta extends FiltrosComuns {
    public String origem;
    public String grupo;
    public String erro_classe;
    public String id_origem;
    public String correlation_id;
    public String assinatura;
    public String cursor;

    public FiltrosConsulta() {}

    public FiltrosConsulta(String de, String ate) {
        super(de, ate);
    }
}
