"""Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.

Uso: python alterar_status.py <guid>
"""

import sys

from _cliente import zerodlq
from zerodlq import Status, ZeroDLQError

try:
    r = zerodlq.alterar_status(sys.argv[1] if len(sys.argv) > 1 else "", {
        "status": Status.REPROCESSADO,
        "motivo": "reenviado após correção do cadastro",
        "usuario": "usuario.exemplo",
    })
    print(f"{r['status_anterior']} -> {r['status']}")
except ZeroDLQError as erro:
    if erro.erro != "transicao_invalida":
        raise
    print("a falha já está em um status que não permite essa mudança")
