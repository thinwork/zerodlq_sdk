// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
package main

import (
	"context"
	"fmt"
	"log"

	zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"
	"github.com/thinwrok/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	ctx := context.Background()
	cliente := exemplo.Cliente()

	filtros := zerodlq.FiltrosConsulta{FiltrosComuns: exemplo.Periodo(7)}
	filtros.Status = []zerodlq.Status{zerodlq.StatusAberto}

	primeiro := ""
	for falha, err := range cliente.ConsultarTodas(ctx, filtros) {
		if err != nil {
			log.Fatal(err)
		}
		if primeiro == "" {
			primeiro = falha.GUID
		}
		fmt.Println(falha.GUID, falha.Origem, falha.ErroMensagem)
	}

	if primeiro != "" {
		detalhe, err := cliente.Detalhe(ctx, primeiro)
		if err != nil {
			log.Fatal(err)
		}
		for _, h := range detalhe.Historico {
			fmt.Println(h.AlteradoEm, h.StatusNovo)
		}
	}
}
