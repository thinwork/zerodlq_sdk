package br.com.thinwork.zerodlq;

import java.util.Map;

/**
 * Falha a incluir. Campos nulos não são enviados.
 *
 * <p>Por tipo, validado pela API: kafka exige {@code grupo}, {@code particao} e
 * {@code offset_origem}; os demais não aceitam {@code particao} nem {@code offset_origem};
 * api, sql e job exigem {@code id_origem}.
 */
public class NovaFalha {
    public String tipo_origem;
    public String origem;
    public String grupo;
    public Integer particao;
    public Long offset_origem;
    public String id_origem;
    public String chave;
    public String mensagem;
    public Boolean mensagem_base64;
    public Map<String, String> headers;
    public String erro_classe;
    public String erro_mensagem;
    public String stack_trace;
    public Integer tentativas;
    /** ISO 8601 com fuso. */
    public String ocorrido_em;
    public String correlation_id;
    public String responsavel;
}
