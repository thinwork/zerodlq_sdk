"""SDK de servidor do ZeroDLQ (API v1)."""

from .cliente import ZeroDLQ, ZeroDLQError
from .tipos import (
    CampoInvalido,
    Falha,
    FalhaDetalhe,
    FalhaIncluida,
    FiltrosComuns,
    FiltrosConsulta,
    Grupo,
    Historico,
    MudancaStatus,
    NovaFalha,
    Pagina,
    Sistema,
    Status,
    StatusAlterado,
    TipoOrigem,
)

__all__ = [
    "CampoInvalido",
    "Falha",
    "FalhaDetalhe",
    "FalhaIncluida",
    "FiltrosComuns",
    "FiltrosConsulta",
    "Grupo",
    "Historico",
    "MudancaStatus",
    "NovaFalha",
    "Pagina",
    "Sistema",
    "Status",
    "StatusAlterado",
    "TipoOrigem",
    "ZeroDLQ",
    "ZeroDLQError",
]
