// Cliente de navegador do ZeroDLQ. Envia a falha para o backend da SUA aplicação (relay),
// que a repassa à API com a chave. A chave `zdlq_` nunca entra aqui.

/** O que o navegador manda ao relay. `tipo_origem`, `origem` e a chave são do servidor. */
export interface FalhaDoNavegador {
  /** Payload que falhou. Mascare dado pessoal antes de enviar. */
  mensagem: string;
  erro_mensagem: string;
  erro_classe?: string;
  stack_trace?: string;
  id_origem?: string;
  correlation_id?: string;
  /** ISO 8601 com fuso. */
  ocorrido_em?: string;
}

export type Cabecalhos = Record<string, string>;

export interface Opcoes {
  /** Endereço do relay no seu backend. Aceita caminho relativo, como `/api/falhas`. */
  url: string;
  /** Cabeçalhos extras. Use uma função (pode ser `async`) para o JWT atual do usuário. */
  cabecalhos?: Cabecalhos | (() => Cabecalhos | Promise<Cabecalhos>);
  /** Tempo máximo por envio. Padrão: 10000. */
  timeoutMs?: number;
  /** Chamada quando o envio não acontece. Sem ela, a falha de envio é silenciosa. */
  aoNaoEnviar?: (motivo: unknown) => void;
  /** Substituto do `fetch` global (testes). */
  fetch?: typeof fetch;
}

// Um erro em laço não pode virar milhares de requisições simultâneas.
const MAXIMO_EM_VOO = 10;

export class ZeroDLQNavegador {
  readonly #opcoes: Opcoes;
  #emVoo = 0;

  constructor(opcoes: Opcoes) {
    if (!opcoes.url) throw new Error("ZeroDLQ: informe a url do seu backend");
    recusarChave(opcoes.url);
    exigirCanalSeguro(opcoes.url);
    if (typeof opcoes.cabecalhos !== "function") recusarChave(JSON.stringify(opcoes.cabecalhos ?? {}));
    this.#opcoes = opcoes;
  }

  /** Nunca rejeita: devolve `false` se não enviou. Sem repetição automática. */
  async enviar(falha: FalhaDoNavegador): Promise<boolean> {
    if (this.#emVoo >= MAXIMO_EM_VOO) {
      this.#avisar(new Error("ZeroDLQ: envios demais em andamento; falha descartada"));
      return false;
    }
    this.#emVoo++;
    try {
      const { url, cabecalhos, timeoutMs = 10_000, fetch: substituto } = this.#opcoes;
      const signal = AbortSignal.timeout(timeoutMs);
      // O prazo vale também para a função: um token que nunca chega não pode prender a vaga.
      const extras =
        typeof cabecalhos === "function" ? await Promise.race([cabecalhos(), abortado(signal)]) : cabecalhos;
      const headers: Cabecalhos = { "Content-Type": "application/json", ...extras };
      // Só o que o chamador passou: nada da página, do usuário ou stack por conta própria.
      const body = JSON.stringify(falha);
      recusarChave(JSON.stringify(headers));
      recusarChave(body);
      const init: RequestInit = {
        method: "POST",
        headers,
        body,
        redirect: "error", // o JWT vai no cabeçalho
        signal,
      };
      // `fetch(...)` direto: o do navegador falha se for chamado como método de outro objeto.
      const resposta = await (substituto ? substituto(url, init) : fetch(url, init));
      if (!resposta.ok) throw new Error(`ZeroDLQ: o backend respondeu HTTP ${resposta.status}`);
      return true;
    } catch (motivo) {
      this.#avisar(motivo);
      return false;
    } finally {
      this.#emVoo--;
    }
  }

  #avisar(motivo: unknown): void {
    try {
      this.#opcoes.aoNaoEnviar?.(motivo);
    } catch {
      // O aviso também não pode quebrar a tela.
    }
  }
}

function abortado(signal: AbortSignal): Promise<never> {
  return new Promise((_, rejeitar) => signal.addEventListener("abort", () => rejeitar(signal.reason)));
}

// A mensagem não repete o valor recebido.
function recusarChave(texto: string): void {
  if (/zdlq_/i.test(texto)) {
    throw new Error("ZeroDLQ: chave zdlq_ não pode ir para o navegador; ela fica só no backend");
  }
}

// Mesma regra do SDK de servidor, porque o cabeçalho pode levar o JWT do usuário.
function exigirCanalSeguro(url: string): void {
  let partes: URL;
  try {
    // Caminho relativo vale o endereço da página.
    partes = new URL(url, (globalThis as { location?: { href: string } }).location?.href);
  } catch {
    // Relativo sem página (renderização no servidor): o envio falhará e devolverá `false`.
    if (!/^[a-z][a-z0-9+.-]*:/i.test(url)) return;
    throw new Error("ZeroDLQ: url inválida");
  }
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(partes.hostname);
  if (partes.protocol !== "https:" && !(partes.protocol === "http:" && local)) {
    throw new Error("ZeroDLQ: use https (http só para localhost, 127.0.0.1 e [::1])");
  }
}
