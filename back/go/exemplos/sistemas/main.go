// Último contato de cada sistema que a chave enxerga.
package main

import (
	"context"
	"fmt"
	"log"

	"github.com/thinwork/zerodlq_sdk/back/go/exemplos/internal/exemplo"
)

func main() {
	sistemas, err := exemplo.Cliente().Sistemas(context.Background())
	if err != nil {
		log.Fatal(err)
	}
	for _, s := range sistemas {
		if s.UltimoContatoEm == nil {
			fmt.Println(s.Sistema, "sem contato")
		} else {
			fmt.Println(s.Sistema, *s.UltimoContatoEm)
		}
	}
}
