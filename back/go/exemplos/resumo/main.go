// Resumo dos últimos 7 dias: totais, série, maiores causas e situação das falhas abertas.
package main

import (
	"context"
	"errors"
	"fmt"
	"log"

	zerodlq "github.com/thinwork/zerodlq_sdk/back/go"
	"github.com/thinwork/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	p := exemplo.Periodo(7)
	r, err := exemplo.Cliente().Resumo(context.Background(), zerodlq.FiltrosResumo{De: p.De, Ate: p.Ate})
	var e *zerodlq.ErroAPI
	if errors.As(err, &e) && e.Erro == zerodlq.ErroConsultaPesada {
		log.Fatal("período grande demais: reduza a janela ou filtre um sistema")
	}
	if err != nil {
		log.Fatal(err)
	}
	fmt.Printf("%d falhas (antes: %d), baldes de %s\n", r.Total, r.TotalAnterior, r.Intervalo)
	for _, c := range r.PorClasse {
		fmt.Println(c.Total, c.ErroClasse)
	}
	if r.Abertas.CalculadoEm == nil {
		fmt.Println("abertas: ainda não calculadas")
		return
	}
	fmt.Printf("abertas: %d (%d sem responsável), calculado em %s\n", r.Abertas.Total, r.Abertas.SemResponsavel, r.Abertas.CalculadoEm.Format("15:04:05"))
	for _, f := range r.Abertas.PorIdade {
		fmt.Println(f.Faixa, f.S1, f.S2)
	}
}
