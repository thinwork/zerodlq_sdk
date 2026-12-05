// Avisar a cada 5 minutos que o processo que captura as falhas está vivo.
// Rode dentro desse mesmo processo.
import { zerodlq } from "./_cliente.ts";

async function bater() {
  try {
    await zerodlq.batimento();
  } catch (erro) {
    console.error("batimento falhou:", (erro as Error).message);
  }
}

await bater();
setInterval(bater, 5 * 60 * 1000);
