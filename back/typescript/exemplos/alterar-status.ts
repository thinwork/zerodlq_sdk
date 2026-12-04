// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: node alterar-status.ts <guid>
import { Status, ZeroDLQError } from "zerodlq";
import { zerodlq } from "./_cliente.ts";

try {
  const r = await zerodlq.alterarStatus(process.argv[2] ?? "", {
    status: Status.REPROCESSADO,
    motivo: "reenviado após correção do cadastro",
    usuario: "usuario.exemplo",
  });
  console.log(`${r.status_anterior} -> ${r.status}`);
} catch (erro) {
  if (erro instanceof ZeroDLQError && erro.erro === "transicao_invalida") {
    console.log("a falha já está em um status que não permite essa mudança");
  } else {
    throw erro;
  }
}
