// Resumo das últimas 24 horas: chegadas, comparação com o período anterior e falhas abertas.
import { ZeroDLQError } from "zerodlq";
import { periodo, zerodlq } from "./_cliente.ts";

try {
  const resumo = await zerodlq.resumo({ ...periodo(1), tipo_origem: "job" });
  console.log(`${resumo.total} chegadas (antes: ${resumo.total_anterior}), por ${resumo.intervalo}`);
  for (const balde of resumo.serie) console.log(balde.inicio, balde.total);
  console.log("por sistema:", resumo.por_sistema);
  console.log("por classe:", resumo.por_classe);

  const { abertas } = resumo;
  // calculado_em é null até o primeiro cálculo das abertas.
  console.log(`abertas: ${abertas.total}, sem responsável: ${abertas.sem_responsavel}`, abertas.calculado_em);
  for (const { faixa, s1, s2 } of abertas.por_idade) console.log(faixa, s1, s2);
} catch (erro) {
  if (erro instanceof ZeroDLQError && erro.erro === "consulta_pesada") {
    // Repetir a mesma chamada não ajuda: reduza o período ou filtre um sistema.
    console.error("Consulta pesada demais:", erro.message);
  } else {
    throw erro;
  }
}
