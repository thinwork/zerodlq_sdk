// Cliente usado pelos exemplos. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
import { ZeroDLQ } from "zerodlq";

export const zerodlq = new ZeroDLQ({
  url: process.env.ZERODLQ_URL ?? "",
  chave: process.env.ZERODLQ_CHAVE ?? "",
});

/** Últimos `dias` no formato aceito pela consulta. */
export function periodo(dias: number) {
  const ate = new Date();
  const de = new Date(ate.getTime() - dias * 24 * 60 * 60 * 1000);
  return { de: de.toISOString(), ate: ate.toISOString() };
}
