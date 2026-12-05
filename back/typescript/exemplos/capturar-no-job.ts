// Capturar a falha de um job sem perder o erro original se o registro também falhar.
import { zerodlq } from "./_cliente.ts";

async function processarLinha(linha: string): Promise<void> {
  throw new Error(`registro não encontrado na linha ${linha}`);
}

const linha = "1";
try {
  await processarLinha(linha);
} catch (erro) {
  const original = erro as Error;
  try {
    await zerodlq.incluirFalha({
      tipo_origem: "job",
      origem: "job-exemplo",
      id_origem: "execucao-000",
      mensagem: `linha ${linha}`,
      erro_classe: original.name,
      erro_mensagem: original.message,
      stack_trace: original.stack,
    });
  } catch (falhaNoRegistro) {
    // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
    // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
    console.error("não foi possível registrar no ZeroDLQ:", (falhaNoRegistro as Error).message);
  }
  throw original; // o job continua falhando, com o erro original
}
