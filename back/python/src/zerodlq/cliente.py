"""Cliente da API v1 do ZeroDLQ, só com a biblioteca padrão.

Uso apenas no servidor: a chave nunca pode ir para o navegador.
"""

import json
import re
import urllib.error
import urllib.request
from collections.abc import Iterator, Mapping
from urllib.parse import urlencode, urlsplit

from .tipos import (
    CampoInvalido,
    Falha,
    FalhaDetalhe,
    FalhaIncluida,
    FiltrosComuns,
    FiltrosConsulta,
    FiltrosResumo,
    Grupo,
    MudancaStatus,
    NovaFalha,
    Pagina,
    Resumo,
    Sistema,
    StatusAlterado,
)

_HOST_LOCAL = re.compile(r"(localhost|127\.0\.0\.1|\[::1\])(:[0-9]+)?", re.IGNORECASE)


class ZeroDLQError(Exception):
    """Resposta de erro da API. Falha de rede e timeout saem como o erro nativo do `urllib`."""

    def __init__(self, status: int, erro: str, mensagem: str, campos: list[CampoInvalido] | None = None):
        super().__init__(mensagem)
        self.status = status
        self.erro = erro
        self.mensagem = mensagem
        self.campos = campos or []


class _SemRedirecionamento(urllib.request.HTTPRedirectHandler):
    # O urllib segue redirecionamento e reenvia o Authorization. Sem seguir, o 3xx vira erro.
    def redirect_request(self, *args, **kwargs):
        return None


class ZeroDLQ:
    def __init__(self, *, url: str, chave: str, timeout: float = 10.0):
        """`url` é o endereço da instalação (`https://`); `chave`, a chave `zdlq_...` do sistema.

        `timeout` vale, em segundos, para a conexão e para cada leitura ou escrita no socket.
        """
        self._url, local = _validar_url(url)
        if not chave:
            raise ValueError("ZeroDLQ: informe a chave")
        # Validada aqui porque o erro do http.client para cabeçalho inválido mostra o valor.
        if not re.fullmatch(r"[!-~]+", chave):
            raise ValueError("ZeroDLQ: chave inválida (há espaço, quebra de linha ou caractere não ASCII)")
        # Dentro de uma função, a chave não aparece em vars() nem em repr() do cliente.
        self._autorizacao = lambda: f"Bearer {chave}"
        self._timeout = timeout
        handlers: list[urllib.request.BaseHandler] = [_SemRedirecionamento()]
        if local:
            # Em http a chave iria legível a um proxy de variável de ambiente.
            handlers.append(urllib.request.ProxyHandler({}))
        self._abrir = urllib.request.build_opener(*handlers).open

    def __repr__(self) -> str:
        return f"ZeroDLQ(url={self._url!r})"

    def incluir_falha(self, falha: NovaFalha) -> FalhaIncluida:
        """Não é repetida automaticamente: a API aceita duplicata."""
        return self._requisitar("POST", "/v1/mensagens", falha)

    def alterar_status(self, guid: str, mudanca: MudancaStatus) -> StatusAlterado:
        return self._requisitar("PATCH", f"/v1/mensagens/{_segmento(guid)}/status", mudanca)

    def consultar(self, filtros: FiltrosConsulta) -> Pagina:
        """Uma página. Para percorrer todas, use `consultar_todas`."""
        return self._requisitar("GET", "/v1/mensagens" + _query(filtros))

    def consultar_todas(self, filtros: FiltrosConsulta) -> Iterator[Falha]:
        cursor = filtros.get("cursor")
        while True:
            pagina = self.consultar({**filtros, "cursor": cursor})
            yield from pagina["itens"]
            cursor = pagina["proximo_cursor"]
            if not cursor:
                return

    def detalhe(self, guid: str) -> FalhaDetalhe:
        return self._requisitar("GET", f"/v1/mensagens/{_segmento(guid)}")

    def agrupadas(self, filtros: FiltrosComuns) -> list[Grupo]:
        return self._requisitar("GET", "/v1/falhas-agrupadas" + _query(filtros))["grupos"]

    def resumo(self, filtros: FiltrosResumo) -> Resumo:
        """Totais, série e situação das falhas abertas. Só `de`, `ate`, `sistema` e `tipo_origem` vão
        na consulta: `status` e `limite` não existem nesta rota. Não é repetida: a API pode responder
        `consulta_pesada` (503); reduza o período ou filtre um sistema."""
        permitidos = {nome: filtros.get(nome) for nome in ("de", "ate", "sistema", "tipo_origem")}
        return self._requisitar("GET", "/v1/resumo" + _query(permitidos))

    def batimento(self) -> None:
        self._requisitar("POST", "/v1/batimento")

    def sistemas(self) -> list[Sistema]:
        return self._requisitar("GET", "/v1/sistemas")["sistemas"]

    def _requisitar(self, metodo: str, caminho: str, corpo: Mapping | None = None):
        dados = None if corpo is None else json.dumps(corpo, allow_nan=False).encode()
        pedido = urllib.request.Request(self._url + caminho, data=dados, method=metodo)
        pedido.add_unredirected_header("Authorization", self._autorizacao())
        pedido.add_header("Accept", "application/json")
        if dados is not None:
            pedido.add_header("Content-Type", "application/json")

        try:
            with self._abrir(pedido, timeout=self._timeout) as resposta:
                status, bruto = resposta.status, resposta.read()
        except urllib.error.HTTPError as erro:
            with erro:
                status, bruto = erro.code, erro.read()

        if status == 204:
            return None
        try:
            retorno = json.loads(bruto)
        except ValueError:  # proxy, página de erro
            retorno = None
        if 200 <= status < 300 and isinstance(retorno, dict):
            return retorno
        if not isinstance(retorno, dict):
            retorno = {}
        raise ZeroDLQError(
            status,
            retorno.get("erro") or "interno",
            retorno.get("mensagem") or f"Resposta inesperada (HTTP {status})",
            retorno.get("campos"),
        )


def _validar_url(url: str) -> tuple[str, bool]:
    """Devolve a url sem a barra final e se ela é local em http."""
    if not url:
        raise ValueError("ZeroDLQ: informe a url")
    # A mensagem não repete a url: ela pode trazer senha.
    invalida = ValueError(
        "ZeroDLQ: url inválida; use https:// (http:// só para localhost, 127.0.0.1 e [::1]), "
        "sem usuário, query ou fragmento"
    )
    if any(c <= " " or c in "\\?#" for c in url):
        raise invalida
    try:
        partes = urlsplit(url)
        partes.port  # porta não numérica ou fora da faixa lança aqui
    except ValueError:
        raise invalida from None
    if "@" in partes.netloc or not partes.hostname:
        raise invalida
    local = partes.scheme == "http" and _HOST_LOCAL.fullmatch(partes.netloc) is not None
    if partes.scheme != "https" and not local:
        raise invalida
    return url.rstrip("/"), local


def _segmento(guid: str) -> str:
    # Impede que um valor vindo de fora mude o caminho da requisição.
    if not re.fullmatch(r"[0-9a-fA-F-]+", guid):
        raise ValueError("ZeroDLQ: guid inválido")
    return guid


def _query(filtros: Mapping) -> str:
    parametros = {}
    for nome, valor in filtros.items():
        if valor is None:
            continue
        texto = ",".join(map(str, valor)) if isinstance(valor, (list, tuple)) else str(valor)
        if texto:
            parametros[nome] = texto
    return "?" + urlencode(parametros)
