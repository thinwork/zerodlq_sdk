// Capturar o que ninguém tratou. Nada é enviado além do que está escrito aqui.
import { zerodlq } from "./_cliente.ts";

window.addEventListener("unhandledrejection", (evento) => {
  const erro = evento.reason as Error;
  void zerodlq.enviar({
    mensagem: "promessa rejeitada sem tratamento",
    erro_classe: erro?.name,
    erro_mensagem: String(erro?.message ?? erro),
    // Inclua o stack só se quiser: ele pode expor caminhos e dados.
    // stack_trace: erro?.stack,
  });
});
