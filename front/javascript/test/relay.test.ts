// Navegador -> relay -> SDK de servidor -> API falsa, tudo em memória.
import assert from "node:assert/strict";
import { test } from "node:test";
import { ZeroDLQ } from "../../../back/typescript/src/index.ts";
import { criarRelay, responder, type Configuracao } from "../exemplos/supabase/functions/zerodlq-falhas/relay.ts";
import { ZeroDLQNavegador } from "../src/index.ts";

const ORIGEM_WEB = "https://app.exemplo.invalid";
const URL_RELAY = "https://relay.exemplo.invalid/zerodlq-falhas";

function montar(config: Partial<Configuracao> = {}, respostaApi: [number, object] = [201, { guid: "g" }]) {
  const naApi: { auth: string; corpo: any }[] = [];
  const registrador = new ZeroDLQ({
    url: "https://zerodlq.exemplo.invalid",
    chave: "zdlq_xxxxxxxx",
    fetch: (async (_url: string, init: any) => {
      naApi.push({ auth: init.headers.Authorization, corpo: JSON.parse(init.body) });
      return Response.json(respostaApi[1], { status: respostaApi[0] });
    }) as typeof fetch,
  });
  const relay = criarRelay({ origensPermitidas: [ORIGEM_WEB], registrador, origem: "POST /app-web", ...config });
  // Faz o papel do `withSupabase`: valida o token antes de chegar ao relay.
  const autenticado = async (req: Request) =>
    req.headers.get("Authorization") === "Bearer jwt-ficticio"
      ? relay.incluir(req, "usuario-ficticio")
      : responder(401, "faça login");
  const chamar = (init: RequestInit & { headers?: Record<string, string> } = {}) =>
    relay.atender(
      new Request(URL_RELAY, {
        method: "POST",
        ...init,
        headers: { Origin: ORIGEM_WEB, Authorization: "Bearer jwt-ficticio", ...init.headers },
      }),
      autenticado,
    );
  return { chamar, naApi, relay, autenticado };
}

const corpo = (extra: object = {}) => JSON.stringify({ mensagem: "m", erro_mensagem: "e", ...extra });

test("do navegador até a API: só campos permitidos, origem fixa, chave só no servidor", async () => {
  const { relay, autenticado, naApi } = montar();
  const navegador = new ZeroDLQNavegador({
    url: URL_RELAY,
    cabecalhos: async () => ({ Authorization: "Bearer jwt-ficticio" }),
    fetch: ((url: string, init: any) =>
      relay.atender(new Request(url, { ...init, headers: { ...init.headers, Origin: ORIGEM_WEB } }), autenticado)) as typeof fetch,
  });
  const enviou = await navegador.enviar({
    mensagem: "m",
    erro_mensagem: "e",
    correlation_id: "c-000",
    // Campos que o navegador não pode escolher:
    ...({ tipo_origem: "kafka", origem: "outra", responsavel: "x", headers: { a: "b" }, chave: "k" } as object),
  });

  assert.equal(enviou, true);
  const [{ auth, corpo: enviado }] = naApi;
  assert.equal(auth, "Bearer zdlq_xxxxxxxx");
  const { id_origem, ...resto } = enviado;
  assert.match(id_origem, /^[0-9a-f-]{36}$/);
  assert.deepEqual(resto, {
    tipo_origem: "api",
    origem: "POST /app-web",
    mensagem: "m",
    erro_mensagem: "e",
    correlation_id: "c-000",
  });
});

test("CORS restrito: preflight só para origem permitida", async () => {
  const { chamar } = montar();
  const ok = await chamar({ method: "OPTIONS" });
  assert.equal(ok.status, 204);
  assert.equal(ok.headers.get("Access-Control-Allow-Origin"), ORIGEM_WEB);

  const fora = await chamar({ method: "OPTIONS", headers: { Origin: "https://outro.exemplo.invalid" } });
  assert.equal(fora.status, 403);
  assert.equal(fora.headers.get("Access-Control-Allow-Origin"), null);
});

test("sem JWT válido não registra, e o 401 leva o cabeçalho CORS", async () => {
  const { chamar, naApi } = montar();
  const r = await chamar({ body: corpo(), headers: { Authorization: "Bearer outro" } });
  assert.equal(r.status, 401);
  assert.equal(r.headers.get("Access-Control-Allow-Origin"), ORIGEM_WEB);
  assert.equal(naApi.length, 0);
});

test("só inclusão: outros métodos são recusados", async () => {
  const { chamar, naApi } = montar();
  for (const method of ["GET", "PATCH", "PUT", "DELETE"]) assert.equal((await chamar({ method })).status, 405, method);
  assert.equal(naApi.length, 0);
});

test("limita tamanho, mesmo sem Content-Length", async () => {
  const { chamar, naApi } = montar({ maximoBytes: 100 });
  assert.equal((await chamar({ body: corpo({ stack_trace: "x".repeat(200) }) })).status, 413);
  assert.equal(naApi.length, 0);
  assert.equal((await chamar({ body: corpo() })).status, 201);
});

test("limita a taxa por usuário dentro do minuto", async (t) => {
  t.mock.timers.enable({ apis: ["Date"], now: 0 });
  const { chamar, naApi } = montar({ maximoPorMinuto: 2 });
  const status = [];
  for (let i = 0; i < 3; i++) status.push((await chamar({ body: corpo() })).status);
  assert.deepEqual(status, [201, 201, 429]);
  assert.equal(naApi.length, 2);
  t.mock.timers.setTime(60_000);
  assert.equal((await chamar({ body: corpo() })).status, 201);
});

test("entrada inválida é 400 sem chamar a API", async () => {
  const { chamar, naApi } = montar();
  for (const body of ["{", "null", "[]", '{"mensagem":1,"erro_mensagem":"e"}', '{"mensagem":"m"}']) {
    assert.equal((await chamar({ body })).status, 400, body);
  }
  assert.equal(naApi.length, 0);
});

test("o detalhe do erro da API não volta para o navegador", async (t) => {
  t.mock.method(console, "error", () => {});
  const { chamar } = montar({}, [401, { erro: "nao_autenticado", mensagem: "detalhe interno" }]);
  const r = await chamar({ body: corpo() });
  assert.equal(r.status, 502);
  assert.ok(!(await r.text()).includes("detalhe interno"));
});
