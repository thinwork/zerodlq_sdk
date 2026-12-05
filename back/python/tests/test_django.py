import asyncio
import json
import traceback
import unittest

try:
    import django
except ImportError:
    raise unittest.SkipTest("Django não instalado")

from django.conf import settings

from falso import ServidorFalso

if not settings.configured:
    settings.configure(
        DEBUG=False,
        SECRET_KEY="valor-ficticio-de-teste",
        ROOT_URLCONF=__name__,
        ALLOWED_HOSTS=["testserver"],
        MIDDLEWARE=["zerodlq.django.ZeroDLQMiddleware"],
    )
    django.setup()

from django.core.exceptions import ImproperlyConfigured, PermissionDenied
from django.http import Http404, HttpResponse
from django.test import AsyncClient, Client, override_settings
from django.urls import path
from django.views.debug import SafeExceptionReporterFilter

from zerodlq.django import ZeroDLQMiddleware, cliente

CHAVE = "zdlq_xxxxxxxx"


def quebrar(request, pedido):
    raise RuntimeError("falha de exemplo")


def quebrar_grande(request):
    raise ValueError("é" * 10_000 + "\x00\udcff")


def levantar(excecao):
    def view(request):
        raise excecao

    return view


urlpatterns = [
    path("pedidos/<str:pedido>/", quebrar),
    path("grande/", quebrar_grande),
    path("ok/", lambda request: HttpResponse("ok")),
    path("nao-existe/", levantar(Http404())),
    path("proibido/", levantar(PermissionDenied())),
]


def marcar(falha, request):
    falha["responsavel"] = "equipe-exemplo"
    return falha


def descartar(falha, request):
    return None


def explodir(falha, request):
    raise KeyError("segredo-do-hook")


class Middleware(unittest.TestCase):
    def setUp(self):
        self.falso = ServidorFalso()
        self.addCleanup(self.falso.fechar)

    def configurar(self, **extra):
        ajuste = override_settings(ZERODLQ={"URL": self.falso.url, "API_KEY": CHAVE, **extra})
        ajuste.enable()
        self.addCleanup(ajuste.disable)
        return Client(raise_request_exception=False)

    def enviado(self):
        self.assertEqual(len(self.falso.pedidos), 1)
        return json.loads(self.falso.pedidos[0][3])

    def test_registra_como_api_sem_dados_da_requisicao(self):
        http = self.configurar()
        self.falso.respostas.append((201, {}))
        http.cookies["sessao"] = "marca-cookie"
        with self.assertLogs("django.request", "ERROR"):
            resposta = http.post(
                "/pedidos/marca-caminho/?q=marca-query",
                {"campo": "marca-corpo"},
                headers={"X-Teste": "marca-cabecalho", "X-Request-ID": "marca-id"},
            )
        self.assertEqual(resposta.status_code, 500)
        falha = self.enviado()
        self.assertEqual(falha["tipo_origem"], "api")
        self.assertEqual(falha["origem"], "POST /pedidos/<str:pedido>/")
        self.assertEqual(falha["erro_classe"], "RuntimeError")
        self.assertEqual(falha["erro_mensagem"], "falha de exemplo")
        self.assertIn("RuntimeError: falha de exemplo", falha["stack_trace"])
        self.assertTrue(falha["id_origem"] and falha["mensagem"] and falha["ocorrido_em"])
        self.assertEqual(
            set(falha),
            {"tipo_origem", "origem", "id_origem", "mensagem", "erro_classe", "erro_mensagem", "stack_trace", "ocorrido_em"},
        )
        self.assertNotIn(b"marca-", self.falso.pedidos[0][3])

    def test_registra_tambem_em_asgi(self):
        self.configurar()
        self.falso.respostas.append((201, {}))

        async def chamar():
            return await AsyncClient(raise_request_exception=False).get("/pedidos/1/")

        with self.assertLogs("django.request", "ERROR"):
            resposta = asyncio.run(chamar())
        self.assertEqual(resposta.status_code, 500)
        self.assertEqual(self.enviado()["origem"], "GET /pedidos/<str:pedido>/")

    def test_corta_nos_limites_e_tira_caracteres_invalidos(self):
        http = self.configurar()
        self.falso.respostas.append((201, {}))
        with self.assertLogs("django.request", "ERROR"):
            http.get("/grande/")
        falha = self.enviado()
        self.assertEqual(len(falha["erro_mensagem"].encode()), 4096)
        self.assertLessEqual(len(falha["stack_trace"].encode()), 64 * 1024)
        self.assertNotIn("\x00", falha["stack_trace"])

    def test_resposta_nao_muda_quando_o_registro_falha(self):
        casos = {
            "erro 500 da API": {},
            "API fora do ar": {"URL": "http://127.0.0.1:1", "TIMEOUT": 0.5},
            "hook com erro": {"ANTES_DE_ENVIAR": f"{__name__}.explodir"},
        }
        with override_settings(MIDDLEWARE=[]), self.assertLogs("django.request", "ERROR"):
            esperado = Client(raise_request_exception=False).get("/pedidos/1/")
        for nome, extra in casos.items():
            with self.subTest(nome):
                http = self.configurar(**extra)
                self.falso.respostas.append((500, "<html>"))
                with self.assertLogs("zerodlq", "WARNING") as log, self.assertLogs("django.request", "ERROR"):
                    resposta = http.get("/pedidos/1/")
                self.assertEqual((resposta.status_code, resposta.content), (500, esperado.content))
                self.assertNotIn(CHAVE, "".join(log.output))
                self.assertNotIn("segredo-do-hook", "".join(log.output))

    def test_sucesso_e_respostas_4xx_nao_registram(self):
        http = self.configurar()
        with self.assertLogs("django", "WARNING"):
            codigos = [http.get(c).status_code for c in ("/ok/", "/nao-existe/", "/proibido/")]
        self.assertEqual(codigos, [200, 404, 403])
        self.assertEqual(self.falso.pedidos, [])

    def test_antes_de_enviar_altera_ou_descarta(self):
        self.falso.respostas.append((201, {}))
        for hook in ("marcar", "descartar"):
            http = self.configurar(ANTES_DE_ENVIAR=f"{__name__}.{hook}")
            with self.assertLogs("django.request", "ERROR"):
                http.get("/pedidos/1/")
        self.assertEqual(self.enviado()["responsavel"], "equipe-exemplo")

    def test_configuracao_ausente_ou_invalida(self):
        for opcoes in [None, {}, {"URL": "http://zerodlq.exemplo.invalid", "API_KEY": CHAVE}]:
            with override_settings(ZERODLQ=opcoes):
                with self.assertRaises(ImproperlyConfigured):
                    cliente()
                with self.assertRaises(ImproperlyConfigured):
                    ZeroDLQMiddleware(lambda r: None)

    def test_chave_com_quebra_de_linha_nao_aparece_no_erro(self):
        chave = CHAVE + "\r\n"
        with override_settings(ZERODLQ={"URL": self.falso.url, "API_KEY": chave}):
            for construir in (cliente, lambda: ZeroDLQMiddleware(lambda r: None)):
                with self.assertRaises(ImproperlyConfigured) as captura:
                    construir()
                # A mensagem e a cadeia de causas, como sairiam num log.
                self.assertNotIn(CHAVE, "".join(traceback.format_exception(captura.exception)))

    def test_django_oculta_a_chave_nos_relatorios_de_erro(self):
        self.configurar()
        self.assertNotIn(CHAVE, str(SafeExceptionReporterFilter().get_safe_settings()["ZERODLQ"]))


if __name__ == "__main__":
    unittest.main()
