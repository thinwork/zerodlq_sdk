"""Último contato de cada sistema que a chave enxerga."""

from _cliente import zerodlq

for sistema in zerodlq.sistemas():
    print(sistema["sistema"], sistema["ultimo_contato_em"])
