/*
 * ZeroDLQ: interface C de zerodlq.dll (Windows x64). SPDX-License-Identifier: Apache-2.0
 *
 * Uso apenas no servidor: a chave dá acesso aos dados do sistema.
 *
 * TEXTO
 *   Entrada e saída em UTF-8 terminado em NUL. Os JSON usam os nomes de campo do
 *   contrato (openapi.yaml). Campo desconhecido na entrada é recusado.
 *
 * RETORNO
 *   Toda operação devolve um dos códigos ZERODLQ_*. Em `*saida` fica:
 *     sucesso: o JSON de resposta (NULL em zerodlq_criar e zerodlq_batimento);
 *     erro:    {"status":0,"erro":"...","mensagem":"...","campos":[]}
 *              "status" é o HTTP quando o código é ZERODLQ_ERRO_API; nos demais é 0.
 *   `saida` não pode ser NULL: nesse caso nada é executado.
 *
 * MEMÓRIA
 *   Todo texto escrito em `*saida` é liberado com zerodlq_liberar, uma vez. Não use
 *   free(), FreeMem() nem equivalentes. zerodlq_liberar(NULL) não faz nada.
 *   Os textos de entrada continuam sendo do chamador.
 *
 * THREADS
 *   As chamadas são bloqueantes (até timeout_ms por requisição).
 *   O mesmo cliente pode ser usado por várias threads ao mesmo tempo.
 *   zerodlq_destruir só pode ser chamada quando nenhuma thread estiver usando o
 *   cliente, e uma única vez; depois disso o ponteiro é inválido.
 *   Cada `saida` pertence à chamada que a produziu e pode ser liberada em qualquer thread.
 *   Não chame a biblioteca de dentro de DllMain e não a descarregue com FreeLibrary:
 *   pode haver thread de resolução de nomes ainda em execução.
 *
 * ERROS
 *   Nenhum panic atravessa a interface: vira ZERODLQ_ERRO_INTERNO. Falta de memória e
 *   estouro de pilha não são capturáveis e encerram o processo.
 *   Ponteiro NULL é recusado; ponteiro inválido não tem como ser detectado.
 *   Nada é repetido automaticamente. Após ZERODLQ_ERRO_REDE numa inclusão não dá para
 *   saber se ela chegou: reenviar pode criar um registro duplicado.
 */
#ifndef ZERODLQ_H
#define ZERODLQ_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define ZERODLQ_OK           0
#define ZERODLQ_ERRO_API     1 /* a API respondeu com erro (3xx incluído) */
#define ZERODLQ_ERRO_ENTRADA 2 /* argumento recusado, nenhuma requisição feita */
#define ZERODLQ_ERRO_REDE    3 /* rede, TLS ou timeout */
#define ZERODLQ_ERRO_INTERNO 4 /* falha da própria biblioteca */

typedef struct zerodlq_cliente zerodlq_cliente;

/* Versão da biblioteca. Texto estático: não liberar. */
const char *zerodlq_versao(void);

/*
 * config_json: {"url":"https://zerodlq.exemplo.invalid","chave":"zdlq_xxxxxxxx...",
 *               "timeout_ms":10000}   (timeout_ms é opcional, padrão 10000)
 * url só https://; http:// apenas para localhost, 127.0.0.1 e [::1].
 * Em caso de erro, *cliente fica NULL.
 */
int32_t zerodlq_criar(const char *config_json, zerodlq_cliente **cliente, char **saida);

/* Aceita NULL. */
void zerodlq_destruir(zerodlq_cliente *cliente);

void zerodlq_liberar(char *texto);

/* falha_json: NovaFalha. Saída: {"guid","registrado_em","status"} */
int32_t zerodlq_incluir_falha(const zerodlq_cliente *cliente, const char *falha_json, char **saida);

/* mudanca_json: {"status":3,"motivo":"...","usuario":"..."} */
int32_t zerodlq_alterar_status(const zerodlq_cliente *cliente, const char *guid,
                               const char *mudanca_json, char **saida);

/*
 * Uma página. filtros_json: {"de","ate","status":[1,2],"tipo_origem","sistema","limite",
 * "origem","grupo","erro_classe","id_origem","correlation_id","assinatura","cursor"};
 * só "de" e "ate" são obrigatórios. Saída: {"itens":[...],"proximo_cursor":...}
 */
int32_t zerodlq_consultar(const zerodlq_cliente *cliente, const char *filtros_json, char **saida);

/*
 * Como zerodlq_consultar, percorrendo o cursor. Para depois de juntar 10000 itens ou mais:
 * se "proximo_cursor" não for null, chame de novo com ele em "cursor". Um erro no meio
 * descarta o que já tinha sido lido.
 */
int32_t zerodlq_consultar_todas(const zerodlq_cliente *cliente, const char *filtros_json, char **saida);

/* Detalhe com payload, headers, stack trace e histórico. */
int32_t zerodlq_detalhe(const zerodlq_cliente *cliente, const char *guid, char **saida);

/* filtros_json: {"de","ate","status","tipo_origem","sistema","limite"}. Saída: {"grupos":[...]} */
int32_t zerodlq_agrupadas(const zerodlq_cliente *cliente, const char *filtros_json, char **saida);

/*
 * Totais e série do período e situação atual das falhas abertas.
 * filtros_json: {"de","ate","tipo_origem","sistema"}; "de" e "ate" são obrigatórios e "status"
 * e "limite" não existem aqui (campo desconhecido é recusado). Saída: o JSON do schema Resumo
 * do contrato; "abertas.calculado_em" pode ser null.
 * Período grande pode dar ZERODLQ_ERRO_API com status 503 e "erro":"consulta_pesada": reduza a
 * janela ou filtre um sistema; repetir a mesma chamada não ajuda.
 */
int32_t zerodlq_resumo(const zerodlq_cliente *cliente, const char *filtros_json, char **saida);

int32_t zerodlq_batimento(const zerodlq_cliente *cliente, char **saida);

/* Saída: {"sistemas":[...]} */
int32_t zerodlq_sistemas(const zerodlq_cliente *cliente, char **saida);

#ifdef __cplusplus
}
#endif

#endif /* ZERODLQ_H */
