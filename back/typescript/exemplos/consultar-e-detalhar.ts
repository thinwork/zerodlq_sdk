// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
import { Status } from "zerodlq";
import { periodo, zerodlq } from "./_cliente.ts";

let primeiro: string | undefined;
for await (const falha of zerodlq.consultarTodas({ ...periodo(7), status: [Status.ABERTO] })) {
  primeiro ??= falha.guid;
  console.log(falha.guid, falha.origem, falha.erro_mensagem);
}

if (primeiro) {
  const detalhe = await zerodlq.detalhe(primeiro);
  console.log(detalhe.historico);
}
