"""Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira."""

from _cliente import periodo, zerodlq
from zerodlq import Status

primeiro = None
for falha in zerodlq.consultar_todas({**periodo(7), "status": [Status.ABERTO]}):
    primeiro = primeiro or falha["guid"]
    print(falha["guid"], falha["origem"], falha["erro_mensagem"])

if primeiro:
    print(zerodlq.detalhe(primeiro)["historico"])
