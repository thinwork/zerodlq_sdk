// Causas que mais se repetem nos últimos 30 dias.
package main

import (
	"context"
	"fmt"
	"log"

	"github.com/thinwrok/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	filtros := exemplo.Periodo(30)
	filtros.Limite = 10
	grupos, err := exemplo.Cliente().Agrupadas(context.Background(), filtros)
	if err != nil {
		log.Fatal(err)
	}
	for _, g := range grupos {
		origem, mensagem := "", ""
		if g.Origem != nil {
			origem = *g.Origem
		}
		if g.ExemploErroMensagem != nil {
			mensagem = *g.ExemploErroMensagem
		}
		fmt.Println(g.Total, origem, mensagem, g.PorStatus)
	}
}
