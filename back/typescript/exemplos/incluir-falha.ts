// Registrar uma falha de um consumidor de fila.
import { zerodlq } from "./_cliente.ts";

const falha = await zerodlq.incluirFalha({
  tipo_origem: "kafka",
  origem: "exemplo.pedidos",
  grupo: "grupo-exemplo",
  particao: 0,
  offset_origem: 1,
  chave: "PEDIDO-000",
  mensagem: JSON.stringify({
    pedido: "PEDIDO-000",
    cliente: { cpf: "000.000.000-00", email: "cliente@exemplo.invalid" },
  }),
  erro_classe: "ErroDeValidacao",
  erro_mensagem: "campo valor ausente",
  tentativas: 3,
  ocorrido_em: new Date().toISOString(),
});

console.log(falha.guid, falha.status);
