"""Causas que mais se repetem nos últimos 30 dias."""

from _cliente import periodo, zerodlq

for grupo in zerodlq.agrupadas({**periodo(30), "limite": 10}):
    print(grupo["total"], grupo["origem"], grupo["exemplo_erro_mensagem"], grupo["por_status"])
