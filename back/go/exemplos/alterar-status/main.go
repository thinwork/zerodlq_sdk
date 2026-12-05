// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: go run ./exemplos/alterar-status <guid>
package main

import (
	"context"
	"errors"
	"fmt"
	"log"
	"os"

	zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"
	"github.com/thinwrok/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	if len(os.Args) != 2 {
		log.Fatal("uso: alterar-status <guid>")
	}
	r, err := exemplo.Cliente().AlterarStatus(context.Background(), os.Args[1], zerodlq.MudancaStatus{
		Status:  zerodlq.StatusReprocessado,
		Motivo:  "reenviado após correção do cadastro",
		Usuario: "usuario.exemplo",
	})
	var erroAPI *zerodlq.ErroAPI
	if errors.As(err, &erroAPI) && erroAPI.Erro == zerodlq.ErroTransicaoInvalida {
		fmt.Println("a falha já está em um status que não permite essa mudança")
		return
	}
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(r.StatusAnterior, "->", r.Status)
}
