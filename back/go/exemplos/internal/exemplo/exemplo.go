// Package exemplo tem o que os exemplos compartilham. Defina antes de rodar:
//
//	ZERODLQ_URL=https://zerodlq.exemplo.invalid
//	ZERODLQ_CHAVE=zdlq_xxxxxxxx...
package exemplo

import (
	"log"
	"os"
	"time"

	zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"
)

// Cliente cria o cliente com as variáveis de ambiente.
func Cliente() *zerodlq.Cliente {
	c, err := zerodlq.Novo(zerodlq.Opcoes{
		URL:   os.Getenv("ZERODLQ_URL"),
		Chave: os.Getenv("ZERODLQ_CHAVE"),
	})
	if err != nil {
		log.Fatal(err)
	}
	return c
}

// Periodo devolve os filtros dos últimos dias.
func Periodo(dias int) zerodlq.FiltrosComuns {
	ate := time.Now()
	return zerodlq.FiltrosComuns{De: ate.Add(-time.Duration(dias) * 24 * time.Hour), Ate: ate}
}
