package br.com.thinwork.zerodlq;

import java.util.Map;

public class Grupo {
    public String assinatura;
    public String sistema;
    public String origem;
    public String erro_classe;
    public String exemplo_erro_mensagem;
    public long total;
    /** Contagem por status; as chaves são "1" a "4". */
    public Map<String, Long> por_status;
    public String primeiro_registro;
    public String ultimo_registro;
}
