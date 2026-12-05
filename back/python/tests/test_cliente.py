import json
import os
import pickle
import unittest
from unittest import mock
from urllib.parse import parse_qs, urlsplit

from falso import ServidorFalso
from zerodlq import Status, ZeroDLQ, ZeroDLQError

CHAVE = "zdlq_xxxxxxxx"
GUID = "00000000-0000-0000-0000-000000000000"
PERIODO = {"de": "2000-01-01T00:00:00+00:00", "ate": "2000-01-02T00:00:00Z"}
FALHA = {
    "tipo_origem": "job",
    "origem": "job-exemplo",
    "id_origem": "execucao-000",
    "mensagem": "linha 1 — ção",
    "erro_mensagem": "exemplo",
}


class ComServidor(unittest.TestCase):
    def setUp(self):
        self.falso = ServidorFalso()
        self.addCleanup(self.falso.fechar)
        self.api = ZeroDLQ(url=self.falso.url + "/", chave=CHAVE)

    def responder(self, *respostas):
        self.falso.respostas.extend(respostas)

    def caminhos(self):
        return [urlsplit(p[1]).path for p in self.falso.pedidos]


class Operacoes(ComServidor):
    def test_incluir_falha_envia_post_autenticado(self):
        self.responder((201, {"guid": GUID, "registrado_em": PERIODO["de"], "status": 1}))
        self.assertEqual(self.api.incluir_falha(FALHA)["guid"], GUID)
        metodo, caminho, cabecalhos, corpo = self.falso.pedidos[0]
        self.assertEqual((metodo, caminho), ("POST", "/v1/mensagens"))
        self.assertEqual(cabecalhos["Authorization"], f"Bearer {CHAVE}")
        self.assertEqual(cabecalhos["Content-Type"], "application/json")
        self.assertEqual(json.loads(corpo), FALHA)

    def test_alterar_status_envia_patch_no_caminho_do_guid(self):
        self.responder((200, {}))
        self.api.alterar_status(GUID, {"status": Status.FECHADO, "motivo": "exemplo"})
        metodo, caminho, _, corpo = self.falso.pedidos[0]
        self.assertEqual((metodo, caminho), ("PATCH", f"/v1/mensagens/{GUID}/status"))
        self.assertEqual(json.loads(corpo), {"status": 3, "motivo": "exemplo"})

    def test_guid_que_mudaria_o_caminho_e_recusado_antes_da_requisicao(self):
        for guid in ["", "..", "a/b", "a?x=1", "a\n"]:
            with self.assertRaisesRegex(ValueError, "guid inválido"):
                self.api.detalhe(guid)
            with self.assertRaisesRegex(ValueError, "guid inválido"):
                self.api.alterar_status(guid, {"status": 2, "motivo": "x"})
        self.assertEqual(self.falso.pedidos, [])

    def test_consultar_monta_os_filtros_e_omite_os_vazios(self):
        self.responder((200, {"itens": [], "proximo_cursor": None}))
        self.api.consultar(
            {**PERIODO, "status": [Status.ABERTO, 2], "limite": 10, "origem": None, "grupo": ""}
        )
        busca = parse_qs(urlsplit(self.falso.pedidos[0][1]).query, keep_blank_values=True)
        self.assertEqual(
            busca,
            {"de": [PERIODO["de"]], "ate": [PERIODO["ate"]], "status": ["1,2"], "limite": ["10"]},
        )

    def test_consultar_todas_segue_o_cursor_mantendo_os_filtros(self):
        self.responder(
            (200, {"itens": [{"guid": "a"}], "proximo_cursor": "c2"}),
            (200, {"itens": [{"guid": "b"}], "proximo_cursor": None}),
        )
        guids = [f["guid"] for f in self.api.consultar_todas({**PERIODO, "status": [1]})]
        self.assertEqual(guids, ["a", "b"])
        segunda = parse_qs(urlsplit(self.falso.pedidos[1][1]).query)
        self.assertEqual((segunda["cursor"], segunda["status"]), (["c2"], ["1"]))

    def test_detalhe_agrupadas_e_sistemas_usam_os_caminhos_do_contrato(self):
        self.responder((200, {"guid": GUID}), (200, {"grupos": []}), (200, {"sistemas": []}))
        self.api.detalhe(GUID)
        self.assertEqual(self.api.agrupadas(PERIODO), [])
        self.assertEqual(self.api.sistemas(), [])
        self.assertEqual(self.caminhos(), [f"/v1/mensagens/{GUID}", "/v1/falhas-agrupadas", "/v1/sistemas"])

    def test_batimento_nao_envia_corpo_e_aceita_204(self):
        self.responder((204, None))
        self.assertIsNone(self.api.batimento())
        metodo, caminho, cabecalhos, corpo = self.falso.pedidos[0]
        self.assertEqual((metodo, caminho, corpo), ("POST", "/v1/batimento", b""))
        self.assertIsNone(cabecalhos["Content-Type"])


class Erros(ComServidor):
    def test_erro_da_api_vira_zerodlq_error_com_os_campos(self):
        campos = [{"campo": "particao", "problema": "obrigatório"}]
        self.responder((400, {"erro": "validacao", "mensagem": "Campos inválidos.", "campos": campos}))
        with self.assertRaises(ZeroDLQError) as captura:
            self.api.incluir_falha(FALHA)
        e = captura.exception
        self.assertEqual((e.status, e.erro, str(e), e.campos), (400, "validacao", "Campos inválidos.", campos))

    def test_resposta_que_nao_e_json_vira_erro_interno(self):
        self.responder((502, "<html>bad gateway</html>"), (200, "<html>login</html>"), (500, "[1]"))
        for status in (502, 200, 500):
            with self.assertRaises(ZeroDLQError) as captura:
                self.api.sistemas()
            self.assertEqual((captura.exception.status, captura.exception.erro), (status, "interno"))

    def test_redirecionamento_nao_e_seguido(self):
        destino = ServidorFalso()
        self.addCleanup(destino.fechar)
        for status in (301, 302, 303, 307, 308):
            self.responder((status, None, {"Location": destino.url + "/v1/sistemas"}))
            with self.assertRaises(ZeroDLQError) as captura:
                self.api.sistemas()
            self.assertEqual(captura.exception.status, status)
        self.assertEqual(destino.pedidos, [])

    def test_timeout_sai_como_erro_nativo(self):
        import socket

        with socket.create_server(("127.0.0.1", 0)) as mudo:
            api = ZeroDLQ(url=f"http://127.0.0.1:{mudo.getsockname()[1]}", chave=CHAVE, timeout=0.2)
            with self.assertRaises(TimeoutError):
                api.sistemas()


class Seguranca(unittest.TestCase):
    def test_url_so_https_ou_local(self):
        for url in [
            "https://zerodlq.exemplo.invalid",
            "https://zerodlq.exemplo.invalid:8443/base/",
            "http://localhost",
            "http://127.0.0.1:8000",
            "http://[::1]:8000",
        ]:
            ZeroDLQ(url=url, chave=CHAVE)
        for url in [
            "",
            "http://zerodlq.exemplo.invalid",
            "http://localhost.exemplo.invalid",
            "http://127.0.0.1.exemplo.invalid",
            "http://localhost@zerodlq.exemplo.invalid",
            "http://zerodlq.exemplo.invalid\\@localhost",
            "http://[::1].exemplo.invalid",
            "https://usuario:senha@zerodlq.exemplo.invalid",
            "https://zerodlq.exemplo.invalid?x=1",
            "https://zerodlq.exemplo.invalid#x",
            "https://zerodlq.exemplo.invalid:porta",
            "https://",
            "ftp://localhost",
            "file:///etc/hosts",
            "zerodlq.exemplo.invalid",
        ]:
            with self.subTest(url=url), self.assertRaises(ValueError):
                ZeroDLQ(url=url, chave=CHAVE)

    def test_chave_invalida_e_recusada_sem_aparecer_no_erro(self):
        sufixos = ["\n", "\r", "\r\n", "\r\nX: 1", "\t", " ", "\x00", "\x1f", "\x7f", "\x85", "ç"]
        for chave in [" zdlq_xxxxxxxx", "zdlq_xxxx xxxx", *("zdlq_xxxxxxxx" + s for s in sufixos)]:
            with self.assertRaises(ValueError) as captura:
                ZeroDLQ(url="https://zerodlq.exemplo.invalid", chave=chave)
            self.assertNotIn("zdlq_", str(captura.exception))
        for vazia in ["", None]:
            with self.assertRaisesRegex(ValueError, "informe a chave"):
                ZeroDLQ(url="https://zerodlq.exemplo.invalid", chave=vazia)

    def test_a_chave_nao_aparece_ao_imprimir_o_cliente(self):
        api = ZeroDLQ(url="https://zerodlq.exemplo.invalid", chave=CHAVE)
        for texto in (repr(api), str(api), repr(vars(api))):
            self.assertNotIn(CHAVE, texto)
        with self.assertRaises(Exception):  # serializar o cliente levaria a chave junto
            pickle.dumps(api)

    def test_http_local_ignora_proxy_do_ambiente(self):
        falso = ServidorFalso()
        self.addCleanup(falso.fechar)
        falso.respostas.append((200, {"sistemas": []}))
        proxy = "http://127.0.0.1:1"
        with mock.patch.dict(os.environ, {"HTTP_PROXY": proxy, "http_proxy": proxy, "NO_PROXY": "", "no_proxy": ""}):
            ZeroDLQ(url=falso.url, chave=CHAVE).sistemas()
        self.assertEqual(len(falso.pedidos), 1)


if __name__ == "__main__":
    unittest.main()
