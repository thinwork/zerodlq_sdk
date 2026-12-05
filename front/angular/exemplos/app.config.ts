// Trecho para o seu projeto. Não há chave aqui: só o JWT do usuário da sua aplicação.
import { Injectable, inject, provideBrowserGlobalErrorListeners, type ApplicationConfig } from "@angular/core";
import { provideZeroDLQ, provideZeroDLQErrorHandler } from "zerodlq-angular";

/** Troque pelo seu serviço de autenticação. */
@Injectable({ providedIn: "root" })
export class Sessao {
  async token(): Promise<string> {
    return "jwt-ficticio";
  }
}

export const appConfig: ApplicationConfig = {
  providers: [
    // Leva ao ErrorHandler também os erros globais e as promessas rejeitadas.
    provideBrowserGlobalErrorListeners(),
    provideZeroDLQ(() => {
      const sessao = inject(Sessao);
      return {
        url: "/api/falhas",
        cabecalhos: async () => ({ Authorization: `Bearer ${await sessao.token()}` }),
      };
    }),
    // Nada é enviado além do que esta função devolver.
    provideZeroDLQErrorHandler((erro) => ({
      mensagem: "erro não tratado na tela",
      erro_classe: erro instanceof Error ? erro.name : undefined,
      erro_mensagem: erro instanceof Error ? erro.message : String(erro),
    })),
  ],
};
