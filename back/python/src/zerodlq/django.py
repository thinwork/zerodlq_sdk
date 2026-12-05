"""Integração opcional com Django.

    ZERODLQ = {
        "URL": os.environ["ZERODLQ_URL"],
        "API_KEY": os.environ["ZERODLQ_CHAVE"],  # o nome faz o Django ocultar o valor nos relatórios de erro
        "TIMEOUT": 2,                           # opcional; padrão 10 (segundos)
        "ANTES_DE_ENVIAR": "app.zerodlq.mascarar",  # opcional
    }
    MIDDLEWARE = [..., "zerodlq.django.ZeroDLQMiddleware"]  # por último
"""

import logging
import traceback
import uuid
from datetime import datetime, timezone

from django.conf import settings
from django.core.exceptions import BadRequest, ImproperlyConfigured, PermissionDenied, SuspiciousOperation
from django.http import Http404
from django.http.multipartparser import MultiPartParserError
from django.utils.module_loading import import_string

from .cliente import ZeroDLQ
from .tipos import NovaFalha

logger = logging.getLogger("zerodlq")

# O Django transforma estas em resposta 4xx: não são falha não tratada.
_VIRAM_4XX = (Http404, PermissionDenied, SuspiciousOperation, BadRequest, MultiPartParserError)


def cliente() -> ZeroDLQ:
    """Cliente configurado por `settings.ZERODLQ`, para usar em views, tarefas e comandos."""
    opcoes = getattr(settings, "ZERODLQ", None) or {}
    try:
        return ZeroDLQ(url=opcoes.get("URL"), chave=opcoes.get("API_KEY"), timeout=opcoes.get("TIMEOUT", 10.0))
    except ValueError as erro:
        raise ImproperlyConfigured(f"settings.ZERODLQ: {erro}") from erro


class ZeroDLQMiddleware:
    """Registra exceção não tratada de view como `tipo_origem` "api", dentro da própria requisição.

    Não envia corpo, cabeçalhos, query string, caminho preenchido nem usuário. Envia a mensagem
    e o stack trace da exceção. Nunca muda a resposta.
    """

    def __init__(self, get_response):
        self.get_response = get_response
        self._cliente = cliente()
        caminho = settings.ZERODLQ.get("ANTES_DE_ENVIAR")
        self._antes_de_enviar = import_string(caminho) if caminho else None

    def __call__(self, request):
        return self.get_response(request)

    def process_exception(self, request, exception):
        if isinstance(exception, _VIRAM_4XX):
            return None
        try:
            falha = _montar_falha(request, exception)
            if self._antes_de_enviar:
                falha = self._antes_de_enviar(falha, request)
            if falha is not None:
                self._cliente.incluir_falha(falha)
        except Exception as erro:
            # Só o tipo e o código: a mensagem de um erro qualquer pode trazer dado da requisição.
            logger.warning(
                "ZeroDLQ: falha não registrada (%s %s %s)",
                type(erro).__name__,
                getattr(erro, "status", ""),
                getattr(erro, "erro", ""),
            )
        return None


def _montar_falha(request, exception: Exception) -> NovaFalha:
    # A rota do urlconf, não request.path: o caminho preenchido pode ter dado pessoal.
    rota = getattr(request.resolver_match, "route", None)
    origem = f"{request.method} " + (f"/{rota}" if rota is not None else "(rota desconhecida)")
    classe = type(exception).__qualname__
    return {
        "tipo_origem": "api",
        "origem": origem,
        "id_origem": str(uuid.uuid4()),
        "mensagem": f"Exceção não tratada em {origem}",
        "erro_classe": classe,
        # Limites do contrato: acima deles a API recusa o registro inteiro.
        "erro_mensagem": _cortar(str(exception) or classe, 4 * 1024),
        "stack_trace": _cortar("".join(traceback.format_exception(exception)), 64 * 1024, fim=True),
        "ocorrido_em": datetime.now(timezone.utc).isoformat(),
    }


def _cortar(texto: str, limite: int, fim: bool = False) -> str:
    """Corta em bytes UTF-8, tira o caractere nulo e, com `fim`, preserva o final."""
    bruto = texto.replace("\x00", "").encode("utf-8", "replace")
    bruto = bruto[-limite:] if fim else bruto[:limite]
    return bruto.decode("utf-8", "ignore")
