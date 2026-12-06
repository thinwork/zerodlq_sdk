"""Tipos do contrato (openapi.yaml na raiz do repositório). Os campos têm os nomes do contrato."""

from enum import IntEnum
from typing import Literal, NotRequired, Required, TypedDict


class Status(IntEnum):
    ABERTO = 1
    REPROCESSADO = 2
    FECHADO = 3
    CANCELADO = 4


TipoOrigem = Literal["kafka", "mensageria", "api", "sql", "job"]


class NovaFalha(TypedDict):
    """Por tipo, validado pela API: kafka exige `grupo`, `particao` e `offset_origem`; os demais
    não aceitam `particao` nem `offset_origem`; api, sql e job exigem `id_origem`."""

    tipo_origem: TipoOrigem
    origem: str
    grupo: NotRequired[str]
    particao: NotRequired[int]
    offset_origem: NotRequired[int]
    id_origem: NotRequired[str]
    chave: NotRequired[str]
    mensagem: str
    mensagem_base64: NotRequired[bool]
    headers: NotRequired[dict[str, str]]
    erro_classe: NotRequired[str]
    erro_mensagem: str
    stack_trace: NotRequired[str]
    tentativas: NotRequired[int]
    ocorrido_em: NotRequired[str]  # ISO 8601 com fuso
    correlation_id: NotRequired[str]
    responsavel: NotRequired[str]


class FalhaIncluida(TypedDict):
    guid: str
    registrado_em: str
    status: int


class MudancaStatus(TypedDict):
    status: int
    motivo: str
    usuario: NotRequired[str]


class StatusAlterado(TypedDict):
    guid: str
    status_anterior: int
    status: int
    alterado_em: str


class Falha(TypedDict):
    guid: str
    registrado_em: str
    sistema: str
    tipo_origem: TipoOrigem
    origem: str
    grupo: str | None
    particao: int | None
    offset_origem: int | None
    id_origem: str | None
    erro_classe: str | None
    erro_mensagem: str
    tentativas: int | None
    ocorrido_em: str | None
    correlation_id: str | None
    responsavel: str | None
    assinatura: str
    status: int


class Historico(TypedDict):
    status_anterior: int | None
    status_novo: int
    motivo: str | None
    alterado_por_sistema: str | None
    alterado_por_usuario: str | None
    alterado_em: str


class FalhaDetalhe(Falha):
    chave: str | None
    mensagem: str
    mensagem_base64: bool
    headers: dict[str, str] | None
    stack_trace: str | None
    historico: list[Historico]


class FiltrosComuns(TypedDict):
    de: Required[str]  # ISO 8601 com fuso, inclusivo
    ate: Required[str]  # exclusivo; janela de até 31 dias
    status: NotRequired[list[int]]
    tipo_origem: NotRequired[TipoOrigem]
    sistema: NotRequired[str]  # só vale para a chave do painel
    limite: NotRequired[int]  # 1 a 200, padrão 50


class FiltrosConsulta(FiltrosComuns):
    origem: NotRequired[str]
    grupo: NotRequired[str]
    erro_classe: NotRequired[str]
    id_origem: NotRequired[str]
    correlation_id: NotRequired[str]
    assinatura: NotRequired[str]
    cursor: NotRequired[str]


class FiltrosResumo(TypedDict):
    """A rota não aceita `status` nem `limite`: a API responde 400."""

    de: Required[str]  # ISO 8601 com fuso
    ate: Required[str]
    tipo_origem: NotRequired[TipoOrigem]
    sistema: NotRequired[str]  # só vale para a chave do painel


class Pagina(TypedDict):
    itens: list[Falha]
    proximo_cursor: str | None


class Grupo(TypedDict):
    assinatura: str
    sistema: str
    origem: str | None
    erro_classe: str | None
    exemplo_erro_mensagem: str | None
    total: int
    por_status: dict[str, int]
    primeiro_registro: str
    ultimo_registro: str


class Sistema(TypedDict):
    sistema: str
    ultimo_contato_em: str | None


class CampoInvalido(TypedDict):
    campo: str
    problema: str


class PontoSerie(TypedDict):
    inicio: str  # começo do balde
    total: int


class TotalPorSistema(TypedDict):
    sistema: str
    total: int


class TotalPorClasse(TypedDict):
    erro_classe: str  # "sem classe" quando a falha não trouxe classe
    total: int


class TotalPorTipo(TypedDict):
    tipo_origem: TipoOrigem
    total: int


class FaixaIdade(TypedDict):
    faixa: Literal["1h", "24h", "7d", "mais"]
    s1: int  # abertas em status 1
    s2: int  # abertas em status 2


class Abertas(TypedDict):
    calculado_em: str | None  # None até o primeiro cálculo
    total: int
    sem_responsavel: int
    por_idade: list[FaixaIdade]


class Resumo(TypedDict):
    intervalo: Literal["minuto", "hora", "dia"]
    de: str  # janela efetiva
    ate: str
    serie: list[PontoSerie]
    total: int
    total_anterior: int
    por_sistema: list[TotalPorSistema]
    por_classe: list[TotalPorClasse]
    por_tipo: list[TotalPorTipo]
    abertas: Abertas
