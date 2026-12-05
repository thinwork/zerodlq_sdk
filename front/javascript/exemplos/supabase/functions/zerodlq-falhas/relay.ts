// Regras do relay, sem nada específico do Deno para poderem ser testadas.

/** O que o relay precisa do SDK de servidor (`ZeroDLQ` atende). */
export interface Registrador {
  incluirFalha(falha: {
    tipo_origem: "api";
    origem: string;
    id_origem: string;
    mensagem: string;
    erro_mensagem: string;
    erro_classe?: string;
    stack_trace?: string;
    correlation_id?: string;
    ocorrido_em?: string;
  }): Promise<{ guid: string }>;
}

export interface Configuracao {
  /** Origens do seu front, como `https://app.exemplo.invalid`. Sem `*`. */
  origensPermitidas: string[];
  registrador: Registrador;
  /** Fixado no servidor: o navegador não escolhe onde a falha aparece. */
  origem: string;
  maximoBytes?: number;
  maximoPorMinuto?: number;
}

const OPCIONAIS = ["erro_classe", "stack_trace", "id_origem", "correlation_id", "ocorrido_em"] as const;

export function criarRelay(config: Configuracao) {
  const { registrador, origem, maximoBytes = 16 * 1024, maximoPorMinuto = 20 } = config;

  // Limitador em memória: vale por instância da função e zera quando ela reinicia. Com várias
  // instâncias o teto real é maior. Para um teto garantido, conte em banco ou Redis.
  let janela = 0;
  const contagem = new Map<string, number>();

  function excedeu(usuario: string): boolean {
    const atual = Math.floor(Date.now() / 60_000);
    if (atual !== janela) {
      janela = atual;
      contagem.clear();
    }
    const total = (contagem.get(usuario) ?? 0) + 1;
    contagem.set(usuario, total);
    return total > maximoPorMinuto;
  }

  return {
    /**
     * Camada externa: CORS, método e tamanho. Roda antes da autenticação, para o corpo grande
     * ser recusado sem ser carregado inteiro.
     */
    async atender(req: Request, autenticado: (req: Request) => Promise<Response>): Promise<Response> {
      const origemWeb = req.headers.get("Origin");
      if (origemWeb !== null && !config.origensPermitidas.includes(origemWeb)) {
        return responder(403, "origem não permitida");
      }

      let resposta: Response;
      if (req.method === "OPTIONS") {
        resposta = new Response(null, {
          status: 204,
          headers: {
            "Access-Control-Allow-Methods": "POST",
            "Access-Control-Allow-Headers": "authorization, content-type, apikey, x-client-info",
            "Access-Control-Max-Age": "600",
          },
        });
      } else if (req.method !== "POST") {
        resposta = responder(405, "só inclusão (POST)");
      } else {
        const corpo = await lerAte(req, maximoBytes);
        resposta = corpo === null
          ? responder(413, "corpo grande demais")
          : await autenticado(new Request(req.url, { method: "POST", headers: req.headers, body: corpo }));
      }

      const headers = new Headers(resposta.headers);
      headers.set("Vary", "Origin");
      if (origemWeb !== null) headers.set("Access-Control-Allow-Origin", origemWeb);
      return new Response(resposta.body, { status: resposta.status, headers });
    },

    /** Chame só com o usuário já validado pelo JWT. */
    async incluir(req: Request, usuario: string): Promise<Response> {
      if (excedeu(usuario)) return responder(429, "limite de envios atingido");

      let entrada: Record<string, unknown>;
      try {
        entrada = await req.json();
      } catch {
        return responder(400, "JSON inválido");
      }
      const { mensagem, erro_mensagem } = entrada ?? {};
      if (typeof mensagem !== "string" || typeof erro_mensagem !== "string") {
        return responder(400, "mensagem e erro_mensagem são obrigatórios");
      }

      // Cópia campo a campo: qualquer outro campo enviado pelo navegador é descartado.
      const permitidos: Partial<Record<(typeof OPCIONAIS)[number], string>> = {};
      for (const campo of OPCIONAIS) {
        const valor = entrada[campo];
        if (typeof valor === "string" && valor) permitidos[campo] = valor;
      }

      try {
        const { guid } = await registrador.incluirFalha({
          ...permitidos,
          tipo_origem: "api",
          origem,
          id_origem: permitidos.id_origem ?? crypto.randomUUID(),
          mensagem,
          erro_mensagem,
        });
        return Response.json({ guid }, { status: 201 });
      } catch (erro) {
        const status = (erro as { status?: number }).status;
        // Só o status vai para o log; o detalhe não volta para o navegador.
        console.error("ZeroDLQ: inclusão não registrada", status ?? (erro as Error).name);
        if (status === 400 || status === 413) return responder(status, "falha recusada");
        return responder(502, "não foi possível registrar");
      }
    },
  };
}

export function responder(status: number, mensagem: string): Response {
  return Response.json({ mensagem }, { status });
}

// Conta os bytes que chegam: o Content-Length pode faltar ou mentir.
async function lerAte(req: Request, maximo: number): Promise<Uint8Array<ArrayBuffer> | null> {
  const partes: Uint8Array[] = [];
  let total = 0;
  const leitor = req.body?.getReader();
  while (leitor) {
    const { done, value } = await leitor.read();
    if (done) break;
    total += value.byteLength;
    if (total > maximo) {
      await leitor.cancel();
      return null;
    }
    partes.push(value);
  }
  const corpo = new Uint8Array(total);
  let posicao = 0;
  for (const parte of partes) {
    corpo.set(parte, posicao);
    posicao += parte.byteLength;
  }
  return corpo;
}
