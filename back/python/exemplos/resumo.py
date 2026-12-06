"""Resumo dos últimos 7 dias: total, comparação com o período anterior e falhas abertas."""

from _cliente import periodo, zerodlq
from zerodlq import ZeroDLQError

try:
    resumo = zerodlq.resumo(periodo(7))
except ZeroDLQError as erro:
    if erro.erro == "consulta_pesada":  # período grande demais: reduza o período ou filtre um sistema
        raise SystemExit(erro.mensagem)
    raise

print(f"{resumo['total']} falhas (período anterior: {resumo['total_anterior']}), série por {resumo['intervalo']}")
for item in resumo["por_sistema"]:
    print(item["sistema"], item["total"])
abertas = resumo["abertas"]
print("abertas:", abertas["total"], "sem responsável:", abertas["sem_responsavel"], "calculado em:", abertas["calculado_em"])
for faixa in abertas["por_idade"]:
    print(faixa["faixa"], faixa["s1"], faixa["s2"])
