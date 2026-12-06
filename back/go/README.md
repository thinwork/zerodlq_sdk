# ZeroDLQ para Go

SDK de **servidor** da API v1 do ZeroDLQ. Só a biblioteca padrão; Go 1.24 ou superior.

> Não use em programa distribuído ao usuário final nem em WebAssembly no navegador: a chave dá acesso aos dados do sistema e qualquer pessoa conseguiria copiá-la.

## Instalação

Ainda não há versão publicada com tag. Para usar o que está na `main`:

```sh
go get github.com/thinwrok/zerodlq_sdk/back/go@main
```

O pacote se chama `zerodlq`.

## Começando

```go
import zerodlq "github.com/thinwrok/zerodlq_sdk/back/go"

cliente, err := zerodlq.Novo(zerodlq.Opcoes{
	URL:   os.Getenv("ZERODLQ_URL"),   // https://zerodlq.exemplo.invalid
	Chave: os.Getenv("ZERODLQ_CHAVE"), // zdlq_xxxxxxxx...
})
if err != nil {
	log.Fatal(err)
}

falha, err := cliente.IncluirFalha(ctx, zerodlq.NovaFalha{
	TipoOrigem:   zerodlq.TipoJob,
	Origem:       "job-exemplo",
	IDOrigem:     "execucao-000",
	Mensagem:     "linha 1",
	ErroMensagem: "registro não encontrado",
})
```

O SDK envia as datas (`OcorridoEm`, `De`, `Ate`) com microssegundos.

Os campos têm os nomes do contrato (`openapi.yaml`), na grafia do Go: `erro_mensagem` é `ErroMensagem`. O `*Cliente` pode ser compartilhado entre goroutines.

| Método | Faz |
|---|---|
| `IncluirFalha(ctx, falha)` | Registra uma falha. |
| `AlterarStatus(ctx, guid, mudanca)` | Altera somente o status. |
| `Consultar(ctx, filtros)` | Uma página do período. |
| `ConsultarTodas(ctx, filtros)` | Percorre todas as páginas. |
| `Detalhe(ctx, guid)` | Payload, headers, stack trace e histórico. |
| `Agrupadas(ctx, filtros)` | Causas que mais se repetem. |
| `Resumo(ctx, filtros)` | Totais, série do período e situação das falhas abertas (painel). |
| `Batimento(ctx)` | Avisa que o processo está vivo. |
| `Sistemas(ctx)` | Último contato de cada sistema. |

## Resumo

`Resumo(ctx, zerodlq.FiltrosResumo{De, Ate, TipoOrigem, Sistema})`: `De` e `Ate` são obrigatórios; esta rota não tem `Status` nem `Limite`. `Intervalo` (`minuto`, `hora` ou `dia`) vem da janela pedida, e `De`/`Ate` da resposta são a janela efetiva, que pode ser maior que a pedida. `Abertas` mostra a situação atual e ignora o período; `Abertas.CalculadoEm` é `nil` até o primeiro cálculo.

Período grande pode voltar 503 com `ErroConsultaPesada`: reduza a janela ou filtre um sistema. O SDK não repete a chamada, e repetir a mesma não ajuda.

```go
r, err := cliente.Resumo(ctx, zerodlq.FiltrosResumo{De: de, Ate: ate, Sistema: "sistema-exemplo"})
var e *zerodlq.ErroAPI
if errors.As(err, &e) && e.Erro == zerodlq.ErroConsultaPesada {
	// reduza a janela
}
```

## Campos

- `Particao`, `OffsetOrigem` e `Tentativas` aceitam 0, por isso são ponteiros: use `zerodlq.Num(0)`.
- Nos demais opcionais, o valor zero não é enviado.
- Nas respostas, o que a API devolve como `null` é ponteiro: confira antes de ler.
- Payload binário: coloque o base64 em `Mensagem` e `MensagemBase64: true`. Bytes que não formam UTF-8 válido são trocados por `U+FFFD` pelo `encoding/json`.

## Paginação

```go
filtros := zerodlq.FiltrosConsulta{FiltrosComuns: zerodlq.FiltrosComuns{
	De:     time.Now().Add(-7 * 24 * time.Hour),
	Ate:    time.Now(),
	Status: []zerodlq.Status{zerodlq.StatusAberto},
}}
for falha, err := range cliente.ConsultarTodas(ctx, filtros) {
	if err != nil {
		return err
	}
	fmt.Println(falha.GUID)
}
```

`De` e `Ate` são obrigatórios, com janela de até 31 dias.

## Erros

```go
_, err := cliente.IncluirFalha(ctx, falha)
var erroAPI *zerodlq.ErroAPI
switch {
case errors.As(err, &erroAPI):
	log.Print(erroAPI.Status, erroAPI.Erro, erroAPI.Mensagem, erroAPI.Campos)
case err != nil:
	return err // rede, timeout ou cancelamento: erro nativo de net/http
}
```

Resposta que não é a esperada (página de proxy, redirecionamento) vira `ErroAPI` com `Erro` igual a `interno`. Códigos e significados em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Tipos para requisições e respostas.
- Erro da API como `*ErroAPI`.
- Paginação por cursor.
- Tempo máximo por requisição (`Opcoes.Timeout`, padrão 10 s), além do prazo do `context.Context`.

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

## Segurança de transporte

- Só `https://`. `http://` é aceito apenas para `localhost`, `127.0.0.1` e `[::1]`.
- Redirecionamento não é seguido.
- A chave não aparece ao imprimir o cliente ou as opções, nem nas mensagens de erro do SDK. Exceção do Go: o `fmt` não chama o método de formatação de campos não exportados; se você guardar `Opcoes` num campo assim e imprimir a estrutura que o contém, a chave aparece. Guarde o `*Cliente`, não as opções.
- O SDK usa o TLS do runtime (`http.DefaultTransport`, inclusive o proxy das variáveis `HTTPS_PROXY` e `NO_PROXY`) e não define curvas, cifras nem versão. Se o seu programa alterar o `http.DefaultTransport`, a alteração vale também para o SDK.
- A partir do Go 1.24, com `CurvePreferences` nil, a troca de chaves híbrida X25519MLKEM768 é oferecida por padrão ([notas do Go 1.24](https://go.dev/doc/go1.24)). Ela só é usada se o servidor (ou o proxy no caminho que termina o TLS) também a oferecer, e pode ser desligada com `GODEBUG=tlsmlkem=0` ou diretiva `godebug` no seu programa. Isso diz respeito à troca de chaves, não aos certificados.

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios. A partir de `back/go`:

```sh
ZERODLQ_URL=https://zerodlq.exemplo.invalid ZERODLQ_CHAVE=zdlq_xxxxxxxx... go run ./exemplos/incluir-falha
```

No PowerShell:

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
go run ./exemplos/incluir-falha
```

Os outros: `alterar-status <guid>`, `consultar-e-detalhar`, `falhas-agrupadas`, `resumo`, `capturar-no-job`, `batimento`, `sistemas`.

## Desenvolvimento

```sh
go vet ./...
go test ./...   # sem rede externa: servidor local com httptest
```

**Verificado:** `go vet` e `go test -race` no CI com Go 1.24.0 e 1.27.4 (Linux); as oito operações contra uma instância de teste da API (Go 1.27, Linux, HTTP local). Não verificado: HTTPS contra um servidor real.
