package br.com.thinwork.zerodlq;

public class MudancaStatus {
    public int status;
    /** De 1 a 500 caracteres. */
    public String motivo;
    /** Opcional, informativo. */
    public String usuario;

    public MudancaStatus() {}

    public MudancaStatus(int status, String motivo) {
        this.status = status;
        this.motivo = motivo;
    }
}
