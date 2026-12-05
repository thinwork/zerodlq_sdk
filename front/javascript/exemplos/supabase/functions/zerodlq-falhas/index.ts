// Edge Function do Supabase: relay entre o navegador e o ZeroDLQ.
// `zerodlq.ts` é o SDK de servidor, copiado de back/typescript/src/index.ts (ver o README).
import { withSupabase } from "npm:@supabase/server@1";
import { criarRelay, responder } from "./relay.ts";
import { ZeroDLQ } from "./zerodlq.ts";

function segredo(nome: string): string {
  const valor = Deno.env.get(nome);
  if (!valor) throw new Error(`defina o secret ${nome}`);
  return valor;
}

const relay = criarRelay({
  origensPermitidas: segredo("ORIGENS_PERMITIDAS").split(",").map((o) => o.trim()),
  registrador: new ZeroDLQ({ url: segredo("ZERODLQ_URL"), chave: segredo("ZERODLQ_CHAVE") }),
  origem: "POST /app-web",
});

// `auth: "user"` valida a assinatura e a validade do JWT do usuário. O CORS é o do relay,
// restrito, no lugar do padrão (`*`) da biblioteca.
const autenticado = withSupabase({ auth: "user", cors: "disabled" }, async (req, ctx) => {
  const usuario = ctx.userClaims;
  if (!usuario?.id || usuario.role !== "authenticated") return responder(401, "faça login");
  return relay.incluir(req, usuario.id);
});

export default {
  fetch: (req: Request) => relay.atender(req, autenticado),
};
