// Causas que mais se repetem nos últimos 30 dias.
import { periodo, zerodlq } from "./_cliente.ts";

for (const grupo of await zerodlq.agrupadas({ ...periodo(30), limite: 10 })) {
  console.log(grupo.total, grupo.origem, grupo.exemplo_erro_mensagem, grupo.por_status);
}
