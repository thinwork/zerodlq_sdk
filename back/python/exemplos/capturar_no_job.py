"""Capturar a falha de um job sem perder o erro original se o registro também falhar."""

import logging
import traceback

from _cliente import zerodlq


def processar_linha(linha: str) -> None:
    raise LookupError(f"registro não encontrado na linha {linha}")


linha = "1"
try:
    processar_linha(linha)
except Exception as original:
    try:
        zerodlq.incluir_falha({
            "tipo_origem": "job",
            "origem": "job-exemplo",
            "id_origem": "execucao-000",
            "mensagem": f"linha {linha}",
            "erro_classe": type(original).__name__,
            "erro_mensagem": str(original),
            "stack_trace": traceback.format_exc(),
        })
    except Exception as falha_no_registro:
        # Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
        # inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
        logging.error("não foi possível registrar no ZeroDLQ: %s", falha_no_registro)
    raise original  # o job continua falhando, com o erro original
