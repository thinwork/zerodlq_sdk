import assert from "node:assert/strict";
import { createServer } from "node:http";
import type { AddressInfo } from "node:net";
import { test } from "node:test";
import { inspect } from "node:util";
import { Status, ZeroDLQ, ZeroDLQError } from "../src/index.ts";

const CHAVE = "zdlq_xxxxxxxx";
const GUID = "00000000-0000-0000-0000-000000000000";
const PERIODO = { de: "2000-01-01T00:00:00Z", ate: "2000-01-02T00:00:00Z" };

interface Chamada {
  url: string;
  init: RequestInit & { headers: Record<string, string> };
}

function cliente(...respostas: [status: number, corpo?: unknown][]) {
  const chamadas: Chamada[] = [];
  const falso = (async (url: string, init: Chamada["init"]) => {
    chamadas.push({ url, init });
    const [status, corpo] = respostas.shift()!;
    const texto = typeof corpo === "string" ? corpo : corpo === undefined ? null : JSON.stringify(corpo);
    return new Response(texto, { status });
  }) as unknown as typeof fetch;
  const api = new ZeroDLQ({ url: "https://api.exemplo.invalid/", chave: CHAVE, fetch: falso });
  return { api, chamadas };
}

test("incluirFalha envia POST autenticado com o corpo", async () => {
  const { api, chamadas } = cliente([201, { guid: GUID, registrado_em: PERIODO.de, status: 1 }]);
  const falha = {
    tipo_origem: "job" as const,
    origem: "job-exemplo",
    id_origem: "execucao-000",
    mensagem: "linha 1",
    erro_mensagem: "exemplo",
  };
  const r = await api.incluirFalha(falha);

  assert.equal(r.guid, GUID);
  const [{ url, init }] = chamadas;
  assert.equal(url, "https://api.exemplo.invalid/v1/mensagens");
  assert.equal(init.method, "POST");
  assert.equal(init.headers.Authorization, `Bearer ${CHAVE}`);
  assert.equal(init.headers["Content-Type"], "application/json");
  assert.deepEqual(JSON.parse(init.body as string), falha);
  assert.ok(init.signal);
});

test("alterarStatus envia PATCH no caminho do guid", async () => {
  const { api, chamadas } = cliente([200, {}]);
  await api.alterarStatus(GUID, { status: Status.FECHADO, motivo: "exemplo" });
  assert.equal(chamadas[0].url, `https://api.exemplo.invalid/v1/mensagens/${GUID}/status`);
  assert.equal(chamadas[0].init.method, "PATCH");
});

test("guid que mudaria o caminho é recusado antes da requisição", async () => {
  const { api, chamadas } = cliente();
  for (const guid of ["", "..", "a/b", "a?x=1"]) {
    await assert.rejects(api.detalhe(guid), /guid inválido/);
    await assert.rejects(api.alterarStatus(guid, { status: 2, motivo: "x" }), /guid inválido/);
  }
  assert.equal(chamadas.length, 0);
});

test("consultar monta os filtros e omite os vazios", async () => {
  const { api, chamadas } = cliente([200, { itens: [], proximo_cursor: null }]);
  await api.consultar({ ...PERIODO, status: [1, 2], limite: 10, origem: undefined, grupo: "" });
  const busca = new URL(chamadas[0].url).searchParams;
  assert.equal(busca.get("status"), "1,2");
  assert.equal(busca.get("limite"), "10");
  assert.equal(busca.get("de"), PERIODO.de);
  assert.equal(busca.has("origem"), false);
  assert.equal(busca.has("grupo"), false);
  assert.equal(chamadas[0].init.body, undefined);
});

test("consultarTodas segue o cursor mantendo os filtros", async () => {
  const { api, chamadas } = cliente(
    [200, { itens: [{ guid: "a" }], proximo_cursor: "c2" }],
    [200, { itens: [{ guid: "b" }], proximo_cursor: null }],
  );
  const guids: string[] = [];
  for await (const falha of api.consultarTodas({ ...PERIODO, status: [1] })) guids.push(falha.guid);

  assert.deepEqual(guids, ["a", "b"]);
  const segunda = new URL(chamadas[1].url).searchParams;
  assert.equal(segunda.get("cursor"), "c2");
  assert.equal(segunda.get("status"), "1");
});

test("detalhe, agrupadas e sistemas usam os caminhos do contrato", async () => {
  const { api, chamadas } = cliente([200, { guid: GUID }], [200, { grupos: [] }], [200, { sistemas: [] }]);
  await api.detalhe(GUID);
  assert.deepEqual(await api.agrupadas(PERIODO), []);
  assert.deepEqual(await api.sistemas(), []);
  assert.deepEqual(
    chamadas.map((c) => new URL(c.url).pathname),
    [`/v1/mensagens/${GUID}`, "/v1/falhas-agrupadas", "/v1/sistemas"],
  );
});

const RESUMO = {
  intervalo: "hora",
  de: "2000-01-01T00:00:00Z",
  ate: "2000-01-02T00:00:00Z",
  serie: [{ inicio: "2000-01-01T00:00:00Z", total: 3 }],
  total: 3,
  total_anterior: 1,
  por_sistema: [{ sistema: "sistema-exemplo", total: 3 }],
  por_classe: [{ erro_classe: "sem classe", total: 3 }],
  por_tipo: [{ tipo_origem: "job", total: 3 }],
  abertas: {
    calculado_em: null,
    total: 2,
    sem_responsavel: 1,
    por_idade: [
      { faixa: "1h", s1: 1, s2: 0 },
      { faixa: "24h", s1: 0, s2: 1 },
      { faixa: "7d", s1: 0, s2: 0 },
      { faixa: "mais", s1: 0, s2: 0 },
    ],
  },
};

test("resumo usa GET /v1/resumo e devolve a resposta tipada", async () => {
  const preenchido = { ...RESUMO, abertas: { ...RESUMO.abertas, calculado_em: "2000-01-02T00:00:00Z" } };
  const { api, chamadas } = cliente([200, RESUMO], [200, preenchido]);

  const r = await api.resumo(PERIODO);
  assert.deepEqual(r, RESUMO);
  assert.equal(r.abertas.calculado_em, null);
  const { pathname, searchParams } = new URL(chamadas[0].url);
  assert.equal(pathname, "/v1/resumo");
  assert.equal(chamadas[0].init.method, "GET");
  assert.equal(chamadas[0].init.body, undefined);
  assert.equal(searchParams.get("de"), PERIODO.de);
  assert.equal(searchParams.get("ate"), PERIODO.ate);
  assert.equal(searchParams.has("sistema"), false);
  assert.equal(searchParams.has("tipo_origem"), false);

  assert.equal((await api.resumo(PERIODO)).abertas.calculado_em, "2000-01-02T00:00:00Z");
});

test("resumo aceita os três intervalos", async () => {
  const { api } = cliente(
    [200, { ...RESUMO, intervalo: "minuto" }],
    [200, { ...RESUMO, intervalo: "hora" }],
    [200, { ...RESUMO, intervalo: "dia" }],
  );
  const lidos = [(await api.resumo(PERIODO)).intervalo, (await api.resumo(PERIODO)).intervalo, (await api.resumo(PERIODO)).intervalo];
  assert.deepEqual(lidos, ["minuto", "hora", "dia"]);
});

test("resumo envia sistema e tipo_origem e nunca status nem limite", async () => {
  const { api, chamadas } = cliente([200, RESUMO]);
  // `as never` simula quem ignora os tipos (JavaScript): status e limite não podem chegar à API.
  await api.resumo({ ...PERIODO, sistema: "sistema-exemplo", tipo_origem: "kafka", status: [1], limite: 10 } as never);
  const busca = new URL(chamadas[0].url).searchParams;
  assert.equal(busca.get("sistema"), "sistema-exemplo");
  assert.equal(busca.get("tipo_origem"), "kafka");
  assert.equal(busca.has("status"), false);
  assert.equal(busca.has("limite"), false);
});

test("resumo: 503 consulta_pesada vira ZeroDLQError e não é repetido", async () => {
  const { api, chamadas } = cliente([503, { erro: "consulta_pesada", mensagem: "Consulta pesada demais." }]);
  await assert.rejects(api.resumo(PERIODO), (e: unknown) => {
    assert.ok(e instanceof ZeroDLQError);
    assert.equal(e.status, 503);
    assert.equal(e.erro, "consulta_pesada");
    assert.equal(e.message, "Consulta pesada demais.");
    return true;
  });
  assert.equal(chamadas.length, 1);
});

test("resumo: 400 vira ZeroDLQError com os campos", async () => {
  const campos = [{ campo: "de", problema: "obrigatório" }];
  const { api } = cliente([400, { erro: "validacao", mensagem: "Campos inválidos.", campos }]);
  await assert.rejects(api.resumo(PERIODO), { name: "ZeroDLQError", status: 400, erro: "validacao", campos });
});

test("batimento não envia corpo e aceita 204", async () => {
  const { api, chamadas } = cliente([204]);
  assert.equal(await api.batimento(), undefined);
  assert.equal(chamadas[0].init.body, undefined);
  assert.equal(chamadas[0].init.headers["Content-Type"], undefined);
});

test("erro da API vira ZeroDLQError com os campos", async () => {
  const campos = [{ campo: "particao", problema: "obrigatório" }];
  const { api } = cliente([400, { erro: "validacao", mensagem: "Campos inválidos.", campos }]);
  await assert.rejects(api.incluirFalha({ tipo_origem: "kafka", origem: "t", mensagem: "m", erro_mensagem: "e" }), (e: unknown) => {
    assert.ok(e instanceof ZeroDLQError);
    assert.equal(e.status, 400);
    assert.equal(e.erro, "validacao");
    assert.equal(e.message, "Campos inválidos.");
    assert.deepEqual(e.campos, campos);
    return true;
  });
});

test("resposta que não é JSON vira erro interno", async () => {
  const { api } = cliente([502, "<html>bad gateway</html>"], [200, "<html>login</html>"]);
  await assert.rejects(api.sistemas(), { name: "ZeroDLQError", status: 502, erro: "interno" });
  await assert.rejects(api.sistemas(), { name: "ZeroDLQError", status: 200, erro: "interno" });
});

test("a chave não aparece ao imprimir o cliente", () => {
  const { api } = cliente();
  assert.ok(!inspect(api, { showHidden: true, depth: 5 }).includes(CHAVE));
  assert.ok(!JSON.stringify(api).includes(CHAVE));
});

test("só https; http apenas para a própria máquina", () => {
  const criar = (url: string) => new ZeroDLQ({ url, chave: CHAVE });
  for (const url of ["https://api.exemplo.invalid", "http://localhost:8080", "http://127.0.0.1", "http://[::1]:3000/base"]) {
    assert.doesNotThrow(() => criar(url), url);
  }
  for (const url of ["http://api.exemplo.invalid", "http://localhost.exemplo.invalid", "http://localhost@exemplo.invalid", "ftp://localhost", "api.exemplo.invalid", "/v1"]) {
    assert.throws(() => criar(url), /ZeroDLQ: (use https|url inválida)/, url);
  }
});

test("chave com espaço, quebra de linha ou controle é recusada sem ser repetida no erro", () => {
  for (const sobra of ["\nresto", "\n", "\r\n", " ", " resto", "\t", "\u0000", "\u007f"]) {
    assert.throws(
      () => new ZeroDLQ({ url: "https://api.exemplo.invalid", chave: CHAVE + sobra }),
      (e: Error) => /chave com caractere inválido/.test(e.message) && !e.message.includes(CHAVE),
      JSON.stringify(sobra),
    );
  }
});

// Servidor na própria máquina: nada sai para a rede.
test("redirecionamento não é seguido e vira erro", async () => {
  const caminhos: string[] = [];
  const servidor = createServer((req, res) => {
    caminhos.push(req.url!);
    res.writeHead(307, { Location: "/outro-lugar" }).end();
  });
  await new Promise<void>((ok) => servidor.listen(0, "127.0.0.1", ok));
  try {
    const { port } = servidor.address() as AddressInfo;
    const api = new ZeroDLQ({ url: `http://127.0.0.1:${port}`, chave: CHAVE });
    await assert.rejects(api.sistemas(), { name: "ZeroDLQError", status: 307, erro: "interno" });
    assert.deepEqual(caminhos, ["/v1/sistemas"]);
  } finally {
    servidor.close();
  }
});
