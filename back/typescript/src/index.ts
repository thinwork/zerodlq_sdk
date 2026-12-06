// Cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
// Uso apenas no servidor: a chave nunca pode ir para o navegador.

export type Status = 1 | 2 | 3 | 4;

export const Status = {
  ABERTO: 1,
  REPROCESSADO: 2,
  FECHADO: 3,
  CANCELADO: 4,
} as const;

export type TipoOrigem = "kafka" | "mensageria" | "api" | "sql" | "job";

/**
 * Por tipo, validado pela API: kafka exige `grupo`, `particao` e `offset_origem`; os demais
 * não aceitam `particao` nem `offset_origem`; api, sql e job exigem `id_origem`.
 */
export interface NovaFalha {
  tipo_origem: TipoOrigem;
  origem: string;
  grupo?: string;
  particao?: number;
  offset_origem?: number;
  id_origem?: string;
  chave?: string;
  mensagem: string;
  mensagem_base64?: boolean;
  headers?: Record<string, string>;
  erro_classe?: string;
  erro_mensagem: string;
  stack_trace?: string;
  tentativas?: number;
  /** ISO 8601 com fuso. */
  ocorrido_em?: string;
  correlation_id?: string;
  responsavel?: string;
}

export interface FalhaIncluida {
  guid: string;
  registrado_em: string;
  status: Status;
}

export interface MudancaStatus {
  status: Status;
  motivo: string;
  usuario?: string;
}

export interface StatusAlterado {
  guid: string;
  status_anterior: Status;
  status: Status;
  alterado_em: string;
}

export interface Falha {
  guid: string;
  registrado_em: string;
  sistema: string;
  tipo_origem: TipoOrigem;
  origem: string;
  grupo: string | null;
  particao: number | null;
  offset_origem: number | null;
  id_origem: string | null;
  erro_classe: string | null;
  erro_mensagem: string;
  tentativas: number | null;
  ocorrido_em: string | null;
  correlation_id: string | null;
  responsavel: string | null;
  assinatura: string;
  status: Status;
}

export interface Historico {
  status_anterior: Status | null;
  status_novo: Status;
  motivo: string | null;
  alterado_por_sistema: string | null;
  alterado_por_usuario: string | null;
  alterado_em: string;
}

export interface FalhaDetalhe extends Falha {
  chave: string | null;
  mensagem: string;
  mensagem_base64: boolean;
  headers: Record<string, string> | null;
  stack_trace: string | null;
  historico: Historico[];
}

export interface FiltrosComuns {
  /** Início do período (ISO 8601 com fuso), inclusivo. */
  de: string;
  /** Fim do período, exclusivo. Janela de até 31 dias. */
  ate: string;
  status?: Status[];
  tipo_origem?: TipoOrigem;
  /** Só vale para a chave do painel. */
  sistema?: string;
  /** 1 a 200, padrão 50. */
  limite?: number;
}

export interface FiltrosConsulta extends FiltrosComuns {
  origem?: string;
  grupo?: string;
  erro_classe?: string;
  id_origem?: string;
  correlation_id?: string;
  assinatura?: string;
  cursor?: string;
}

export interface Pagina {
  itens: Falha[];
  proximo_cursor: string | null;
}

export interface Grupo {
  assinatura: string;
  sistema: string;
  origem: string | null;
  erro_classe: string | null;
  exemplo_erro_mensagem: string | null;
  total: number;
  por_status: Record<string, number>;
  primeiro_registro: string;
  ultimo_registro: string;
}

export interface Sistema {
  sistema: string;
  ultimo_contato_em: string | null;
}

/** Não há `status` nem `limite` no resumo: a API recusa (400). */
export interface FiltrosResumo {
  /** Início do período (ISO 8601 com fuso), inclusivo. */
  de: string;
  /** Fim do período, exclusivo. */
  ate: string;
  tipo_origem?: TipoOrigem;
  /** Só vale para a chave do painel. */
  sistema?: string;
}

export interface ResumoSerie {
  inicio: string;
  total: number;
}

export interface ResumoPorSistema {
  sistema: string;
  total: number;
}

export interface ResumoPorClasse {
  /** Sem classe na falha: vem o texto `sem classe`. */
  erro_classe: string;
  total: number;
}

export interface ResumoPorTipo {
  tipo_origem: TipoOrigem;
  total: number;
}

export interface ResumoPorIdade {
  /** `1h` até 1 h; `24h` de 1 a 24 h; `7d` de 1 a 7 dias; `mais` acima de 7 dias. */
  faixa: "1h" | "24h" | "7d" | "mais";
  /** Contagem em status 1. */
  s1: number;
  /** Contagem em status 2. */
  s2: number;
}

/** Situação atual das falhas em status 1 e 2; ignora `de` e `ate`. */
export interface ResumoAbertas {
  /** `null` até o primeiro cálculo. */
  calculado_em: string | null;
  total: number;
  sem_responsavel: number;
  por_idade: ResumoPorIdade[];
}

export interface Resumo {
  /** `minuto` se a janela pedida tem até 1 h; `hora` até 48 h; senão `dia`. */
  intervalo: "minuto" | "hora" | "dia";
  /** Início efetivo da janela (acima de 1 h, arredondado para a hora cheia UTC). */
  de: string;
  /** Fim efetivo da janela. */
  ate: string;
  serie: ResumoSerie[];
  total: number;
  total_anterior: number;
  por_sistema: ResumoPorSistema[];
  por_classe: ResumoPorClasse[];
  por_tipo: ResumoPorTipo[];
  abertas: ResumoAbertas;
}

export type CodigoErro =
  | "validacao"
  | "nao_autenticado"
  | "nao_encontrada"
  | "transicao_invalida"
  | "muito_grande"
  | "tipo_nao_suportado"
  | "indisponivel"
  | "consulta_pesada"
  | "interno";

export interface CampoInvalido {
  campo: string;
  problema: string;
}

/** Resposta de erro da API. Falha de rede e timeout saem como o erro nativo do `fetch`. */
export class ZeroDLQError extends Error {
  readonly status: number;
  readonly erro: CodigoErro;
  readonly campos: CampoInvalido[];

  constructor(status: number, erro: CodigoErro, mensagem: string, campos: CampoInvalido[] = []) {
    super(mensagem);
    this.name = "ZeroDLQError";
    this.status = status;
    this.erro = erro;
    this.campos = campos;
  }
}

export interface Opcoes {
  /** Endereço da instalação, por exemplo `https://zerodlq.exemplo.invalid`. `http://` só em localhost. */
  url: string;
  /** Chave `zdlq_...` do sistema. Leia de variável de ambiente ou cofre. */
  chave: string;
  /** Tempo máximo por requisição. Padrão: 10000. */
  timeoutMs?: number;
  /** Substituto do `fetch` global (proxy, testes). */
  fetch?: typeof fetch;
}

type Parametros = Record<string, string | number | Status[] | undefined>;

export class ZeroDLQ {
  // Campo privado: a chave não aparece em console.log nem em JSON.stringify do cliente.
  readonly #chave: string;
  readonly #url: string;
  readonly #timeoutMs: number;
  readonly #fetch: typeof fetch;

  constructor(opcoes: Opcoes) {
    if (!opcoes.url) throw new Error("ZeroDLQ: informe a url");
    if (!opcoes.chave) throw new Error("ZeroDLQ: informe a chave");
    // Quebra de linha no meio da chave faria o fetch citá-la na mensagem de erro.
    if (!/^[\x21-\x7e]+$/.test(opcoes.chave)) throw new Error("ZeroDLQ: chave com caractere inválido");
    validarUrl(opcoes.url);
    this.#url = opcoes.url.replace(/\/+$/, "");
    this.#chave = opcoes.chave;
    this.#timeoutMs = opcoes.timeoutMs ?? 10_000;
    // Sem o invólucro, alguns runtimes recusam o fetch global chamado como método.
    this.#fetch = opcoes.fetch ?? ((entrada, init) => fetch(entrada, init));
  }

  /** Não é repetida automaticamente: a API aceita duplicata. */
  incluirFalha(falha: NovaFalha): Promise<FalhaIncluida> {
    return this.#requisitar("POST", "/v1/mensagens", falha);
  }

  async alterarStatus(guid: string, mudanca: MudancaStatus): Promise<StatusAlterado> {
    return this.#requisitar("PATCH", `/v1/mensagens/${segmento(guid)}/status`, mudanca);
  }

  /** Uma página. Para percorrer todas, use `consultarTodas`. */
  consultar(filtros: FiltrosConsulta): Promise<Pagina> {
    return this.#requisitar("GET", "/v1/mensagens" + query(filtros as unknown as Parametros));
  }

  async *consultarTodas(filtros: FiltrosConsulta): AsyncGenerator<Falha> {
    let cursor = filtros.cursor;
    do {
      const pagina = await this.consultar({ ...filtros, cursor });
      yield* pagina.itens;
      cursor = pagina.proximo_cursor ?? undefined;
    } while (cursor);
  }

  async detalhe(guid: string): Promise<FalhaDetalhe> {
    return this.#requisitar("GET", `/v1/mensagens/${segmento(guid)}`);
  }

  async agrupadas(filtros: FiltrosComuns): Promise<Grupo[]> {
    const caminho = "/v1/falhas-agrupadas" + query(filtros as unknown as Parametros);
    return (await this.#requisitar<{ grupos: Grupo[] }>("GET", caminho)).grupos;
  }

  /**
   * Totais, série e falhas abertas do período. Erro 503 `consulta_pesada`: a consulta passou
   * do limite de tempo; reduza o período ou filtre um sistema. Não é repetida: repetir não ajuda.
   */
  resumo(filtros: FiltrosResumo): Promise<Resumo> {
    const { de, ate, sistema, tipo_origem } = filtros;
    return this.#requisitar("GET", "/v1/resumo" + query({ de, ate, sistema, tipo_origem }));
  }

  batimento(): Promise<void> {
    return this.#requisitar("POST", "/v1/batimento");
  }

  async sistemas(): Promise<Sistema[]> {
    return (await this.#requisitar<{ sistemas: Sistema[] }>("GET", "/v1/sistemas")).sistemas;
  }

  async #requisitar<T>(metodo: string, caminho: string, corpo?: object): Promise<T> {
    const headers: Record<string, string> = {
      Authorization: `Bearer ${this.#chave}`,
      Accept: "application/json",
    };
    if (corpo) headers["Content-Type"] = "application/json";

    const resposta = await this.#fetch(this.#url + caminho, {
      method: metodo,
      headers,
      body: corpo && JSON.stringify(corpo),
      // A chave vai no cabeçalho: 3xx não é seguido e vira ZeroDLQError. "manual" em vez de
      // "error" porque nem todo runtime aceita "error".
      redirect: "manual",
      signal: AbortSignal.timeout(this.#timeoutMs),
    });

    if (resposta.status === 204) return undefined as T;
    const texto = await resposta.text();
    let json: any;
    try {
      json = JSON.parse(texto);
    } catch {
      // Resposta que não é JSON (proxy, página de erro).
    }
    if (!resposta.ok || json === undefined) {
      throw new ZeroDLQError(
        resposta.status,
        json?.erro ?? "interno",
        json?.mensagem ?? `Resposta inesperada (HTTP ${resposta.status})`,
        json?.campos,
      );
    }
    return json as T;
  }
}

// A chave só trafega cifrada; http fica restrito à própria máquina.
function validarUrl(url: string): void {
  let partes: URL;
  try {
    partes = new URL(url);
  } catch {
    throw new Error("ZeroDLQ: url inválida");
  }
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(partes.hostname);
  if (partes.protocol !== "https:" && !(partes.protocol === "http:" && local)) {
    throw new Error("ZeroDLQ: use https (http só para localhost, 127.0.0.1 e [::1])");
  }
}

// Impede que um valor vindo de fora mude o caminho da requisição.
function segmento(guid: string): string {
  if (!/^[0-9a-fA-F-]+$/.test(guid)) throw new Error("ZeroDLQ: guid inválido");
  return guid;
}

function query(parametros: Parametros): string {
  const busca = new URLSearchParams();
  for (const [nome, valor] of Object.entries(parametros)) {
    if (valor === undefined) continue;
    const texto = String(valor);
    if (texto) busca.set(nome, texto);
  }
  return `?${busca}`;
}
