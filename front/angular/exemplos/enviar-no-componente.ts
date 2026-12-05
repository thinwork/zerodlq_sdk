// Registrar de dentro de um componente a falha que você já trata.
import { Component, inject } from "@angular/core";
import { ZeroDLQNavegador } from "zerodlq-angular";

@Component({
  selector: "app-pedido",
  template: `<button type="button" (click)="salvar()">Salvar</button>`,
})
export class PedidoComponent {
  private readonly zerodlq = inject(ZeroDLQNavegador);

  async salvar(): Promise<void> {
    const pedido = { numero: "000" };
    try {
      throw new Error("serviço indisponível");
    } catch (erro) {
      // `enviar` nunca rejeita. Mascare dado pessoal antes.
      void this.zerodlq.enviar({
        mensagem: JSON.stringify(pedido),
        erro_mensagem: (erro as Error).message,
      });
    }
  }
}
