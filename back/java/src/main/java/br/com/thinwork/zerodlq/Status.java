package br.com.thinwork.zerodlq;

/** Valores de status. Os status {@code FECHADO} e {@code CANCELADO} são finais. */
public final class Status {
    public static final int ABERTO = 1;
    public static final int REPROCESSADO = 2;
    public static final int FECHADO = 3;
    public static final int CANCELADO = 4;

    private Status() {}
}
