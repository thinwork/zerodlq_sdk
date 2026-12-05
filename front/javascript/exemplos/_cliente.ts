// Cliente usado pelos exemplos. Repare: não há chave aqui, só o JWT do usuário da sua aplicação.
import { ZeroDLQNavegador } from "zerodlq-web";

/** Troque pela leitura da sessão da sua biblioteca de autenticação. */
async function tokenDoUsuario(): Promise<string> {
  return "jwt-ficticio";
}

export const zerodlq = new ZeroDLQNavegador({
  url: "/api/falhas",
  cabecalhos: async () => ({ Authorization: `Bearer ${await tokenDoUsuario()}` }),
  aoNaoEnviar: (motivo) => console.warn("falha não registrada:", motivo),
});
