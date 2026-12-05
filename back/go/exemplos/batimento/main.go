// Avisar a cada 5 minutos que o processo que captura as falhas está vivo.
// Rode dentro desse mesmo processo.
package main

import (
	"context"
	"log"
	"os"
	"os/signal"
	"time"

	"github.com/thinwrok/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	ctx, parar := signal.NotifyContext(context.Background(), os.Interrupt)
	defer parar()
	cliente := exemplo.Cliente()

	relogio := time.NewTicker(5 * time.Minute)
	defer relogio.Stop()
	for {
		if err := cliente.Batimento(ctx); err != nil && ctx.Err() == nil {
			log.Print("batimento falhou: ", err)
		}
		select {
		case <-ctx.Done():
			return
		case <-relogio.C:
		}
	}
}
