// Último contato de cada sistema que a chave enxerga.
import { zerodlq } from "./_cliente.ts";

for (const s of await zerodlq.sistemas()) console.log(s.sistema, s.ultimo_contato_em);
