// Injeção de dependência real do Angular sobre o pacote já compilado (rode `npm run build` antes).
import { readFileSync } from "node:fs";
import assert from "node:assert/strict";
import { test } from "node:test";
import {
  ErrorHandler,
  InjectionToken,
  Injector,
  createEnvironmentInjector,
  inject,
  type EnvironmentInjector,
  type EnvironmentProviders,
  type Provider,
} from "@angular/core";
import { ZeroDLQNavegador, provideZeroDLQ, provideZeroDLQErrorHandler } from "zerodlq-angular";

const URL_RELAY = "https://app.exemplo.invalid/api/falhas";
const TOKEN = new InjectionToken<string>("token");

const injetor = (providers: (Provider | EnvironmentProviders)[]) =>
  createEnvironmentInjector(providers, Injector.NULL as EnvironmentInjector);

function relayFalso() {
  const chamadas: { headers: Record<string, string>; corpo: unknown }[] = [];
  const fetch = (async (_url: string, init: any) => {
    chamadas.push({ headers: init.headers, corpo: JSON.parse(init.body) });
    return new Response(null, { status: 201 });
  }) as typeof globalThis.fetch;
  return { chamadas, fetch };
}

const assentar = () => new Promise((ok) => setImmediate(ok));

test("provideZeroDLQ entrega um único cliente, configurado com inject()", async () => {
  const { chamadas, fetch } = relayFalso();
  const app = injetor([
    { provide: TOKEN, useValue: "jwt-ficticio" },
    provideZeroDLQ(() => {
      const token = inject(TOKEN);
      return { url: URL_RELAY, fetch, cabecalhos: async () => ({ Authorization: `Bearer ${token}` }) };
    }),
  ]);
  const cliente = app.get(ZeroDLQNavegador);
  assert.equal(app.get(ZeroDLQNavegador), cliente);
  assert.equal(await cliente.enviar({ mensagem: "m", erro_mensagem: "e" }), true);
  assert.equal(chamadas[0].headers.Authorization, "Bearer jwt-ficticio");
});

test("ErrorHandler mantém o console.error e envia só o que o mapeamento devolve", async (t) => {
  const consoleErro = t.mock.method(console, "error", () => {});
  const { chamadas, fetch } = relayFalso();
  const app = injetor([
    provideZeroDLQ({ url: URL_RELAY, fetch }),
    provideZeroDLQErrorHandler((erro) =>
      erro instanceof TypeError ? { mensagem: "tela", erro_mensagem: erro.message } : null,
    ),
  ]);
  const tratador = app.get(ErrorHandler);
  tratador.handleError(new TypeError("exemplo"));
  tratador.handleError(new RangeError("ignorado"));
  await assentar();

  assert.equal(consoleErro.mock.callCount(), 2);
  assert.deepEqual(chamadas.map((c) => c.corpo), [{ mensagem: "tela", erro_mensagem: "exemplo" }]);
});

test("o ErrorHandler não lança quando o mapeamento ou a configuração falham", async (t) => {
  t.mock.method(console, "error", () => {});
  const avisos = t.mock.method(console, "warn", () => {});
  const mapeamentoQuebrado = injetor([
    provideZeroDLQ({ url: URL_RELAY, fetch: relayFalso().fetch }),
    provideZeroDLQErrorHandler(() => {
      throw new Error("mapeamento quebrado");
    }),
  ]);
  const semProvider = injetor([provideZeroDLQErrorHandler(() => ({ mensagem: "m", erro_mensagem: "e" }))]);
  const comChave = injetor([
    provideZeroDLQ({ url: URL_RELAY, cabecalhos: { Authorization: "Bearer zdlq_xxxxxxxx" } }),
    provideZeroDLQErrorHandler(() => ({ mensagem: "m", erro_mensagem: "e" })),
  ]);
  for (const app of [mapeamentoQuebrado, semProvider, comChave]) {
    assert.doesNotThrow(() => app.get(ErrorHandler).handleError(new Error("x")));
  }
  assert.equal(avisos.mock.callCount(), 3);
});

// Peer obrigatório seria instalado sozinho do registro público, onde o nome não é nosso.
test("zerodlq-web continua peer opcional", () => {
  const pacote = JSON.parse(readFileSync(new URL("../package.json", import.meta.url), "utf8"));
  assert.equal(pacote.peerDependenciesMeta?.["zerodlq-web"]?.optional, true);
});
