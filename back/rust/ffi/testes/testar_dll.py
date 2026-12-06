"""Carrega a zerodlq.dll de fora, via ctypes, contra um servidor falso em 127.0.0.1.

Uso, a partir de back/rust:  python ffi/testes/testar_dll.py [caminho-da-dll]
"""

import ctypes as c
import json
import sys
import threading
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

OK, ERRO_API, ERRO_ENTRADA, ERRO_REDE = 0, 1, 2, 3
CHAVE = "zdlq_xxxxxxxx"
GUID = "00000000-0000-0000-0000-000000000000"
DATA = "2000-01-01T00:00:00Z"
FALHA = {"tipo_origem": "job", "origem": "job-exemplo", "id_origem": "execucao-000",
         "mensagem": "linha 1: ação", "erro_mensagem": "exemplo"}
RESUMO = {"intervalo": "hora", "de": DATA, "ate": "2000-01-02T00:00:00Z",
          "serie": [{"inicio": DATA, "total": 3}], "total": 3, "total_anterior": 1,
          "por_sistema": [{"sistema": "sistema-exemplo", "total": 3}],
          "por_classe": [{"erro_classe": "sem classe", "total": 3}],
          "por_tipo": [{"tipo_origem": "kafka", "total": 3}],
          "abertas": {"calculado_em": None, "total": 2, "sem_responsavel": 1,
                      "por_idade": [{"faixa": f, "s1": 0, "s2": 0} for f in ("1h", "24h", "7d", "mais")]}}
ITEM = {"guid": GUID, "registrado_em": DATA, "sistema": "sistema-exemplo", "tipo_origem": "job",
        "origem": "job-exemplo", "grupo": None, "particao": None, "offset_origem": None,
        "id_origem": "execucao-000", "erro_classe": None, "erro_mensagem": "exemplo",
        "tentativas": None, "ocorrido_em": None, "correlation_id": None, "responsavel": None,
        "assinatura": "00", "status": 1}
DETALHE = ITEM | {"chave": None, "mensagem": "linha 1", "mensagem_base64": False,
                  "headers": None, "stack_trace": None, "historico": []}
pedidos = []


class Falso(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def atender(self):
        corpo = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        pedidos.append((self.command, self.path, self.headers.get("Authorization"), corpo))
        caminho, _, query = self.path.partition("?")
        status, resposta = {
            ("POST", "/v1/mensagens"): (201, {"guid": GUID, "registrado_em": DATA, "status": 1}),
            ("PATCH", f"/v1/mensagens/{GUID}/status"):
                (409, {"erro": "transicao_invalida", "mensagem": "Transição não permitida."}),
            ("GET", "/v1/mensagens"):
                (200, {"itens": [ITEM], "proximo_cursor": None if "cursor=" in query else "c2"}),
            ("GET", f"/v1/mensagens/{GUID}"): (200, DETALHE),
            ("GET", "/v1/falhas-agrupadas"): (200, {"grupos": []}),
            ("GET", "/v1/resumo"): (503, {"erro": "consulta_pesada", "mensagem": "Consulta pesada."})
                if "sistema=pesado" in query else (200, RESUMO),
            ("POST", "/v1/batimento"): (204, None),
            ("GET", "/v1/sistemas"): (200, {"sistemas": []}),
        }[(self.command, caminho)]
        dados = b"" if resposta is None else json.dumps(resposta).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(dados)))
        self.end_headers()
        self.wfile.write(dados)

    do_GET = do_POST = do_PATCH = atender


def carregar(caminho):
    dll = c.CDLL(str(caminho))
    texto, cliente, saida = c.c_char_p, c.c_void_p, c.POINTER(c.c_void_p)
    assinaturas = {
        "criar": [texto, c.POINTER(cliente), saida],
        "incluir_falha": [cliente, texto, saida],
        "alterar_status": [cliente, texto, texto, saida],
        "consultar": [cliente, texto, saida],
        "consultar_todas": [cliente, texto, saida],
        "detalhe": [cliente, texto, saida],
        "agrupadas": [cliente, texto, saida],
        "resumo": [cliente, texto, saida],
        "batimento": [cliente, saida],
        "sistemas": [cliente, saida],
    }
    for nome, argumentos in assinaturas.items():
        funcao = getattr(dll, "zerodlq_" + nome)
        funcao.argtypes, funcao.restype = argumentos, c.c_int32
    dll.zerodlq_destruir.argtypes, dll.zerodlq_destruir.restype = [cliente], None
    dll.zerodlq_liberar.argtypes, dll.zerodlq_liberar.restype = [c.c_void_p], None
    dll.zerodlq_versao.argtypes, dll.zerodlq_versao.restype = [], c.c_char_p
    return dll


def conferir(condicao, detalhe=""):
    if not condicao:
        raise SystemExit(f"FALHOU na linha {sys._getframe(1).f_lineno}: {detalhe}")


def main():
    nome = "zerodlq.dll" if sys.platform == "win32" else "libzerodlq.so"
    padrao = Path(__file__).resolve().parents[2] / "target" / "release" / nome
    dll = carregar(Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else padrao)

    def chamar(nome, *argumentos):
        saida = c.c_void_p()
        argumentos = [a.encode() if isinstance(a, str) else json.dumps(a).encode()
                      if isinstance(a, dict) else a for a in argumentos]
        codigo = getattr(dll, "zerodlq_" + nome)(*argumentos, c.byref(saida))
        if not saida.value:
            return codigo, None
        dados = c.string_at(saida.value).decode()
        dll.zerodlq_liberar(saida)
        conferir(CHAVE not in dados, "a chave apareceu na saída")
        return codigo, json.loads(dados)

    servidor = ThreadingHTTPServer(("127.0.0.1", 0), Falso)
    threading.Thread(target=servidor.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{servidor.server_port}"

    conferir(dll.zerodlq_versao() == b"0.1.0")

    cliente = c.c_void_p()
    codigo, erro = chamar("criar", {"url": "http://zerodlq.exemplo.invalid", "chave": CHAVE},
                          c.byref(cliente))
    conferir(codigo == ERRO_ENTRADA and not cliente.value, erro)
    for ruim in ["zdlq_xxxx xxxx", "zdlq_xxxx\n", "zdlq_xxxx\u0001", "zdlq_xxxx\u0000"]:
        codigo, erro = chamar("criar", {"url": url, "chave": ruim}, c.byref(cliente))
        conferir(codigo == ERRO_ENTRADA and not cliente.value and "zdlq_xxxx" not in erro["mensagem"], erro)
    codigo, erro = chamar("criar", {"url": url, "chave": CHAVE, "timeout_ms": 5000}, c.byref(cliente))
    conferir(codigo == OK and cliente.value and erro is None, erro)

    codigo, r = chamar("incluir_falha", cliente, FALHA)
    conferir(codigo == OK and r["guid"] == GUID, r)
    metodo, caminho, autorizacao, corpo = pedidos[-1]
    conferir(autorizacao == f"Bearer {CHAVE}" and json.loads(corpo) == FALHA, pedidos[-1])

    codigo, r = chamar("alterar_status", cliente, GUID, {"status": 3, "motivo": "exemplo"})
    conferir(codigo == ERRO_API and r["status"] == 409 and r["erro"] == "transicao_invalida", r)

    periodo = {"de": DATA, "ate": "2000-01-02T00:00:00Z"}
    codigo, r = chamar("consultar", cliente, periodo)
    conferir(codigo == OK and r["proximo_cursor"] == "c2", r)
    codigo, r = chamar("consultar_todas", cliente, periodo)
    conferir(codigo == OK and len(r["itens"]) == 2 and r["proximo_cursor"] is None, r)
    codigo, r = chamar("detalhe", cliente, GUID)
    conferir(codigo == OK and r["guid"] == GUID and r["historico"] == [], r)
    conferir(chamar("agrupadas", cliente, periodo) == (OK, {"grupos": []}))
    codigo, r = chamar("resumo", cliente, periodo | {"tipo_origem": "kafka"})
    conferir(codigo == OK and r == RESUMO and r["abertas"]["calculado_em"] is None, r)
    conferir("tipo_origem=kafka" in pedidos[-1][1] and "status" not in pedidos[-1][1], pedidos[-1])
    codigo, r = chamar("resumo", cliente, periodo | {"sistema": "pesado"})
    conferir(codigo == ERRO_API and r["status"] == 503 and r["erro"] == "consulta_pesada", r)
    conferir(chamar("batimento", cliente) == (OK, None))
    conferir(chamar("sistemas", cliente) == (OK, {"sistemas": []}))

    # Recusas locais: nulo, JSON ruim, UTF-8 ruim, campo desconhecido, guid que mudaria o caminho.
    antes = len(pedidos)
    for nome, *argumentos in [
        ("batimento", None),
        ("incluir_falha", cliente, None),
        ("incluir_falha", cliente, "{"),
        ("incluir_falha", cliente, FALHA | {"campo_que_nao_existe": 1}),
        ("detalhe", cliente, "../sistemas"),
        ("detalhe", cliente, None),
        ("resumo", cliente, periodo | {"status": [1]}),
        ("resumo", cliente, periodo | {"limite": 10}),
    ]:
        codigo, r = chamar(nome, *argumentos)
        conferir(codigo == ERRO_ENTRADA and r["erro"] == "entrada", (nome, r))
    saida = c.c_void_p()
    conferir(dll.zerodlq_incluir_falha(cliente, b"\xff", c.byref(saida)) == ERRO_ENTRADA)
    dll.zerodlq_liberar(saida)
    conferir(dll.zerodlq_incluir_falha(cliente, json.dumps(FALHA).encode(), None) == ERRO_ENTRADA)
    conferir(len(pedidos) == antes, "houve requisição para entrada recusada")

    # Mesmo cliente em várias threads.
    with ThreadPoolExecutor(8) as grupo:
        conferir(all(x == (OK, None) for x in grupo.map(lambda _: chamar("batimento", cliente), range(40))))

    servidor.shutdown()
    servidor.server_close()
    codigo, r = chamar("batimento", cliente)
    conferir(codigo == ERRO_REDE and r["erro"] == "rede", r)

    dll.zerodlq_destruir(cliente)
    dll.zerodlq_destruir(None)
    dll.zerodlq_liberar(None)
    print(f"OK: DLL chamada via ctypes, {len(pedidos)} requisições")


if __name__ == "__main__":
    main()
