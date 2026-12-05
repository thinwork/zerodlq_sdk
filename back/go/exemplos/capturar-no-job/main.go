// Capturar a falha de um job sem perder o erro original se o registro também falhar.
package main

import (
	"context"
	"fmt"
	"log"

	zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"
	"github.com/thinwrok/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func processarLinha(linha string) error {
	return fmt.Errorf("registro não encontrado na linha %s", linha)
}

func main() {
	cliente := exemplo.Cliente()
	linha := "1"

	original := processarLinha(linha)
	if original == nil {
		return
	}
	// Contexto próprio: o do job pode já estar cancelado quando a falha acontece.
	_, err := cliente.IncluirFalha(context.Background(), zerodlq.NovaFalha{
		TipoOrigem:   zerodlq.TipoJob,
		Origem:       "job-exemplo",
		IDOrigem:     "execucao-000",
		Mensagem:     "linha " + linha,
		ErroClasse:   fmt.Sprintf("%T", original),
		ErroMensagem: original.Error(),
	})
	if err != nil {
		// Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
		// inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
		log.Print("não foi possível registrar no ZeroDLQ: ", err)
	}
	log.Fatal(original) // o job continua falhando, com o erro original
}
