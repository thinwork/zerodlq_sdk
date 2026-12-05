package br.com.thinwork.zerodlq;

import java.util.List;

/**
 * Resposta de erro da API. Falha de rede e timeout saem como
 * {@link java.io.UncheckedIOException}.
 */
public class ZeroDLQException extends RuntimeException {
    private static final long serialVersionUID = 1L;

    private final int status;
    private final String erro;
    private final transient List<CampoInvalido> campos;

    ZeroDLQException(int status, String erro, String mensagem, List<CampoInvalido> campos) {
        super(mensagem);
        this.status = status;
        this.erro = erro;
        this.campos = campos;
    }

    /** Status HTTP. */
    public int status() {
        return status;
    }

    /** Código do contrato, por exemplo {@code validacao} ou {@code transicao_invalida}. */
    public String erro() {
        return erro;
    }

    /** O mesmo que {@link #getMessage()}. */
    public String mensagem() {
        return getMessage();
    }

    /** Nunca nulo. */
    public List<CampoInvalido> campos() {
        return campos == null ? List.of() : campos;
    }

    public static class CampoInvalido {
        public String campo;
        public String problema;
    }
}
