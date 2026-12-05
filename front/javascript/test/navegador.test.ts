import assert from "node:assert/strict";
import { test } from "node:test";
import { ZeroDLQNavegador, type Opcoes } from "../src/index.ts";

const URL_RELAY = "https://app.exemplo.invalid/api/falhas";
const FALHA = { mensagem: "linha 1", erro_mensagem: "exemplo" };

function cliente(opcoes: Partial<Opcoes> = {}, status = 201) {
  const chamadas: { url: string; init: RequestInit & { headers: Record<string, string> } }[] = [];
  const motivos: Error[] = [];
  const falso = (async (url: string, init: any) => {
    chamadas.push({ url, init });
    return new Response(null, { status });
  }) as typeof fetch;
  const api = new ZeroDLQNavegador({
    url: URL_RELAY,
    fetch: falso,
    aoNaoEnviar: (m) => motivos.push(m as Error),
    ...opcoes,
  });
  return { api, chamadas, motivos };
}

test("envia só o que foi passado, sem dados da página e sem seguir redirecionamento", async () => {
  const { api, chamadas } = cliente();
  assert.equal(await api.enviar(FALHA), true);
  const [{ url, init }] = chamadas;
  assert.equal(url, URL_RELAY);
  assert.equal(init.method, "POST");
  assert.equal(init.redirect, "error");
  assert.deepEqual(init.headers, { "Content-Type": "application/json" });
  assert.deepEqual(JSON.parse(init.body as string), FALHA);
  assert.ok(init.signal);
});

test("cabeçalhos vindos de função assíncrona são pedidos a cada envio", async () => {
  let n = 0;
  const { api, chamadas } = cliente({ cabecalhos: async () => ({ Authorization: `Bearer jwt-ficticio-${++n}` }) });
  await api.enviar(FALHA);
  await api.enviar(FALHA);
  assert.deepEqual(
    chamadas.map((c) => c.init.headers.Authorization),
    ["Bearer jwt-ficticio-1", "Bearer jwt-ficticio-2"],
  );
});

test("chave zdlq_ é recusada na construção sem aparecer no erro", () => {
  for (const opcoes of [
    { cabecalhos: { Authorization: "Bearer zdlq_xxxxxxxx" } },
    { cabecalhos: { "X-Chave": "ZDLQ_xxxxxxxx" } },
    { url: `${URL_RELAY}?chave=zdlq_xxxxxxxx` },
  ] as Partial<Opcoes>[]) {
    assert.throws(() => cliente(opcoes), (e: Error) => /chave zdlq_/.test(e.message) && !/xxxxxxxx/.test(e.message));
  }
});

test("chave zdlq_ vinda da função de cabeçalhos ou do corpo não é enviada", async () => {
  const peloCabecalho = cliente({ cabecalhos: () => ({ Authorization: "Bearer zdlq_xxxxxxxx" }) });
  assert.equal(await peloCabecalho.api.enviar(FALHA), false);
  const peloCorpo = cliente();
  assert.equal(await peloCorpo.api.enviar({ ...FALHA, erro_mensagem: "falhou com zdlq_xxxxxxxx" }), false);
  assert.equal(peloCabecalho.chamadas.length + peloCorpo.chamadas.length, 0);
});

test("nenhuma falha de envio vira exceção", async () => {
  const circular: any = { ...FALHA };
  circular.eu = circular;
  const casos = [
    cliente({}, 500),
    cliente({ fetch: () => Promise.reject(new TypeError("sem rede")) }),
    cliente({
      fetch: () => {
        throw new Error("síncrono");
      },
    }),
    cliente({ cabecalhos: () => Promise.reject(new Error("sessão expirada")) }),
  ];
  for (const { api, motivos } of casos) {
    assert.equal(await api.enviar(FALHA), false);
    assert.equal(motivos.length, 1);
  }
  assert.equal(await cliente().api.enviar(circular), false);
  const avisoQuebrado = cliente(
    {
      aoNaoEnviar: () => {
        throw new Error("aviso quebrado");
      },
    },
    500,
  );
  assert.equal(await avisoQuebrado.api.enviar(FALHA), false);
});

test("no máximo 10 envios simultâneos; o excedente é descartado", async () => {
  const pendentes: (() => void)[] = [];
  const { api } = cliente({
    fetch: () => new Promise<Response>((ok) => pendentes.push(() => ok(new Response(null, { status: 201 })))),
  });
  const envios = Array.from({ length: 12 }, () => api.enviar(FALHA));
  await new Promise((ok) => setImmediate(ok));
  assert.equal(pendentes.length, 10);
  pendentes.forEach((p) => p());
  assert.equal((await Promise.all(envios)).filter(Boolean).length, 10);
});

test("o fetch global é chamado sem outro this, como o navegador exige", async () => {
  const original = globalThis.fetch;
  globalThis.fetch = function (this: unknown) {
    if (this !== undefined && this !== globalThis) throw new TypeError("Illegal invocation");
    return Promise.resolve(new Response(null, { status: 201 }));
  } as typeof fetch;
  try {
    assert.equal(await new ZeroDLQNavegador({ url: URL_RELAY }).enviar(FALHA), true);
  } finally {
    globalThis.fetch = original;
  }
});

test("só https ou a própria máquina; caminho relativo é aceito", () => {
  for (const url of ["/api/falhas", "https://app.exemplo.invalid", "http://localhost:4200/x", "http://[::1]/x"]) {
    assert.doesNotThrow(() => cliente({ url }), url);
  }
  for (const url of ["http://app.exemplo.invalid", "ws://localhost"]) {
    assert.throws(() => cliente({ url }), /use https/, url);
  }
});

test("caminho relativo numa página http fora da máquina é recusado", () => {
  const global = globalThis as { location?: { href: string } };
  global.location = { href: "http://app.exemplo.invalid/tela" };
  try {
    assert.throws(() => cliente({ url: "/api/falhas" }), /use https/);
  } finally {
    delete global.location;
  }
});

test("função de cabeçalhos que nunca responde cai no prazo", async () => {
  const { api, chamadas } = cliente({ timeoutMs: 20, cabecalhos: () => new Promise<never>(() => {}) });
  // O temporizador de AbortSignal.timeout não segura o processo do Node sozinho.
  const vivo = setTimeout(() => {}, 1000);
  try {
    assert.equal(await api.enviar(FALHA), false);
    assert.equal(chamadas.length, 0);
  } finally {
    clearTimeout(vivo);
  }
});
