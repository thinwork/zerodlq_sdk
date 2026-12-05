"""Avisar que o processo está vivo. Recomendado: a cada 5 minutos, do processo que registra as falhas."""

from _cliente import zerodlq

zerodlq.batimento()
print("batimento enviado")
