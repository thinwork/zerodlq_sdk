package br.com.thinwork.zerodlq;

import java.util.List;
import java.util.Map;

public class FalhaDetalhe extends Falha {
    public String chave;
    public String mensagem;
    public boolean mensagem_base64;
    public Map<String, String> headers;
    public String stack_trace;
    /** Do mais antigo ao mais novo. */
    public List<Historico> historico;
}
