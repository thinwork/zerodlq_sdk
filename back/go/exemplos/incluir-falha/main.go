// Registrar uma falha de um consumidor de fila.
package main

import (
	"context"
	"fmt"
	"log"
	"time"

	zerodlq "github.com/thinwork/zerodlq_sdk/back/go"
	"github.com/thinwork/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	falha, err := exemplo.Cliente().IncluirFalha(context.Background(), zerodlq.NovaFalha{
		TipoOrigem:   zerodlq.TipoKafka,
		Origem:       "exemplo.pedidos",
		Grupo:        "grupo-exemplo",
		Particao:     zerodlq.Num(0),
		OffsetOrigem: zerodlq.Num(1),
		Chave:        "PEDIDO-000",
		Mensagem:     `{"pedido":"PEDIDO-000","cliente":{"cpf":"000.000.000-00","email":"cliente@exemplo.invalid"}}`,
		ErroClasse:   "ErroDeValidacao",
		ErroMensagem: "campo valor ausente",
		Tentativas:   zerodlq.Num(3),
		OcorridoEm:   time.Now(),
	})
	if err != nil {
		log.Fatal(err)
	}
	fmt.Println(falha.GUID, falha.Status)
}
