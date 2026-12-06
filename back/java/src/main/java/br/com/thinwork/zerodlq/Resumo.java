package br.com.thinwork.zerodlq;

import java.util.List;

/** Resposta de {@link ZeroDLQ#resumo}. Campos com os nomes do contrato (schema {@code Resumo}). */
public class Resumo {
    /** {@code minuto}, {@code hora} ou {@code dia}. */
    public String intervalo;
    /** Início efetivo da janela (ISO 8601). */
    public String de;
    /** Fim efetivo da janela (ISO 8601). */
    public String ate;
    /** Completa: balde sem falha vem com {@code total} 0. */
    public List<Balde> serie;
    public long total;
    /** Chegadas na janela de mesma duração imediatamente antes da efetiva. */
    public long total_anterior;
    public List<PorSistema> por_sistema;
    public List<PorClasse> por_classe;
    public List<PorTipo> por_tipo;
    public Abertas abertas;

    public static class Balde {
        /** Começo do balde (ISO 8601). */
        public String inicio;
        public long total;
    }

    public static class PorSistema {
        public String sistema;
        public long total;
    }

    public static class PorClasse {
        public String erro_classe;
        public long total;
    }

    public static class PorTipo {
        public String tipo_origem;
        public long total;
    }

    /** Situação atual das falhas em status 1 e 2; ignora {@code de} e {@code ate}. */
    public static class Abertas {
        /** Nulo até o primeiro cálculo. */
        public String calculado_em;
        public long total;
        public long sem_responsavel;
        /** Sempre as quatro faixas: {@code 1h}, {@code 24h}, {@code 7d} e {@code mais}. */
        public List<Idade> por_idade;
    }

    public static class Idade {
        public String faixa;
        /** Contagem em status 1. */
        public long s1;
        /** Contagem em status 2. */
        public long s2;
    }
}
