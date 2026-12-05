"""Registrar uma falha de um consumidor de fila."""

import json
from datetime import datetime, timezone

from _cliente import zerodlq

falha = zerodlq.incluir_falha({
    "tipo_origem": "kafka",
    "origem": "exemplo.pedidos",
    "grupo": "grupo-exemplo",
    "particao": 0,
    "offset_origem": 1,
    "chave": "PEDIDO-000",
    "mensagem": json.dumps({
        "pedido": "PEDIDO-000",
        "cliente": {"cpf": "000.000.000-00", "email": "cliente@exemplo.invalid"},
    }),
    "erro_classe": "ErroDeValidacao",
    "erro_mensagem": "campo valor ausente",
    "tentativas": 3,
    "ocorrido_em": datetime.now(timezone.utc).isoformat(),
})

print(falha["guid"], falha["status"])
