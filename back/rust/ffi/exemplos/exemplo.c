/*
 * Incluir uma falha pela zerodlq.dll. A partir de back/rust, num "x64 Native Tools
 * Command Prompt" do Visual Studio, depois de `cargo build --release`:
 *
 *   cl /utf-8 /W4 /I include ffi\exemplos\exemplo.c target\release\zerodlq.dll.lib /Fe:target\release\exemplo.exe
 *
 *   set ZERODLQ_CONFIG={"url":"https://zerodlq.exemplo.invalid","chave":"zdlq_xxxxxxxx..."}
 *   target\release\exemplo.exe
 */
#define _CRT_SECURE_NO_WARNINGS
#include <stdio.h>
#include <stdlib.h>

#include "zerodlq.h"

int main(void)
{
    zerodlq_cliente *cliente = NULL;
    char *saida = NULL;
    int32_t codigo;

    /* O JSON traz a chave: leia de variável de ambiente ou cofre, nunca do código. */
    codigo = zerodlq_criar(getenv("ZERODLQ_CONFIG"), &cliente, &saida);
    if (codigo != ZERODLQ_OK) {
        fprintf(stderr, "erro %d: %s\n", (int)codigo, saida);
        zerodlq_liberar(saida);
        return 1;
    }

    codigo = zerodlq_incluir_falha(cliente,
        "{\"tipo_origem\":\"job\",\"origem\":\"job-exemplo\",\"id_origem\":\"execucao-000\","
        "\"mensagem\":\"linha 1\",\"erro_mensagem\":\"exemplo\"}",
        &saida);
    printf("%d: %s\n", (int)codigo, saida);

    zerodlq_liberar(saida);
    zerodlq_destruir(cliente);
    return codigo == ZERODLQ_OK ? 0 : 1;
}
