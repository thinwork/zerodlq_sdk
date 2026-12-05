"""Trechos para o settings.py do seu projeto Django. Instale com o extra: zerodlq[django]."""

import os

ZERODLQ = {
    "URL": os.environ.get("ZERODLQ_URL", ""),  # https://zerodlq.exemplo.invalid
    "API_KEY": os.environ.get("ZERODLQ_CHAVE", ""),  # zdlq_xxxxxxxx...
    "TIMEOUT": 2,  # o envio é feito dentro da requisição: mantenha curto
    "ANTES_DE_ENVIAR": "meuapp.zerodlq.mascarar",
}

MIDDLEWARE = [
    "django.middleware.security.SecurityMiddleware",
    "django.middleware.common.CommonMiddleware",
    "zerodlq.django.ZeroDLQMiddleware",  # por último
]

# Em meuapp/zerodlq.py:
#
# def mascarar(falha, request):
#     falha["erro_mensagem"] = "(omitida)"
#     falha.pop("stack_trace", None)  # o stack trace repete a mensagem
#     return falha
