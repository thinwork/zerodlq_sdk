// Registrar a falha de uma operação da tela.
import { zerodlq } from "./_cliente.ts";

async function salvarPedido(pedido: { numero: string }): Promise<void> {
  throw new Error(`serviço indisponível para o pedido ${pedido.numero}`);
}

const pedido = { numero: "000" };
try {
  await salvarPedido(pedido);
} catch (erro) {
  // `enviar` nunca rejeita; `void` para a tela não esperar por ele.
  // Mande só o necessário e mascare dado pessoal antes.
  void zerodlq.enviar({
    mensagem: JSON.stringify(pedido),
    erro_classe: (erro as Error).name,
    erro_mensagem: (erro as Error).message,
  });
}
