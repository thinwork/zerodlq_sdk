package zerodlq

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"reflect"
	"strings"
	"testing"
	"time"
)

const (
	chave = "zdlq_xxxxxxxx"
	guid  = "00000000-0000-0000-0000-000000000000"
)

var periodo = FiltrosComuns{
	De:  time.Date(2000, 1, 1, 0, 0, 0, 0, time.UTC),
	Ate: time.Date(2000, 1, 2, 0, 0, 0, 0, time.UTC),
}

type resposta struct {
	status int
	corpo  string
}

type chamada struct {
	*http.Request
	corpo string
}

// cliente sobe um servidor local que devolve as respostas na ordem e guarda as chamadas.
func cliente(t *testing.T, respostas ...resposta) (*Cliente, *[]chamada) {
	t.Helper()
	chamadas := &[]chamada{}
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		*chamadas = append(*chamadas, chamada{r, string(b)})
		if len(*chamadas) > len(respostas) {
			t.Errorf("requisição a mais: %s %s", r.Method, r.URL)
			w.WriteHeader(599)
			return
		}
		resp := respostas[len(*chamadas)-1]
		w.WriteHeader(resp.status)
		io.WriteString(w, resp.corpo)
	}))
	t.Cleanup(srv.Close)
	c, err := Novo(Opcoes{URL: srv.URL + "/", Chave: chave})
	if err != nil {
		t.Fatal(err)
	}
	return c, chamadas
}

func TestIncluirFalha(t *testing.T) {
	c, chamadas := cliente(t, resposta{201, `{"guid":"` + guid + `","registrado_em":"2000-01-01T00:00:00Z","status":1}`})
	r, err := c.IncluirFalha(t.Context(), NovaFalha{
		TipoOrigem: TipoKafka, Origem: "exemplo.pedidos", Grupo: "grupo-exemplo",
		Particao: Num(0), OffsetOrigem: Num(0), Mensagem: "", ErroMensagem: "exemplo",
	})
	if err != nil {
		t.Fatal(err)
	}
	if r.GUID != guid || r.Status != StatusAberto || !r.RegistradoEm.Equal(periodo.De) {
		t.Errorf("resposta: %+v", r)
	}
	ch := (*chamadas)[0]
	if ch.Method != "POST" || ch.URL.Path != "/v1/mensagens" {
		t.Errorf("%s %s", ch.Method, ch.URL.Path)
	}
	if ch.Header.Get("Authorization") != "Bearer "+chave || ch.Header.Get("Content-Type") != "application/json" {
		t.Errorf("headers: %v", ch.Header)
	}
	// Zeros válidos vão no corpo; opcionais vazios não (a API rejeita campo proibido).
	var corpo map[string]any
	if err := json.Unmarshal([]byte(ch.corpo), &corpo); err != nil {
		t.Fatal(err)
	}
	esperado := map[string]any{
		"tipo_origem": "kafka", "origem": "exemplo.pedidos", "grupo": "grupo-exemplo",
		"particao": 0.0, "offset_origem": 0.0, "mensagem": "", "erro_mensagem": "exemplo",
	}
	if !reflect.DeepEqual(corpo, esperado) {
		t.Errorf("corpo: %s", ch.corpo)
	}
}

func TestAlterarStatus(t *testing.T) {
	c, chamadas := cliente(t, resposta{200, `{"status_anterior":1,"status":3}`})
	r, err := c.AlterarStatus(t.Context(), guid, MudancaStatus{Status: StatusFechado, Motivo: "exemplo"})
	if err != nil || r.Status != StatusFechado || r.StatusAnterior != StatusAberto {
		t.Fatalf("%+v %v", r, err)
	}
	ch := (*chamadas)[0]
	if ch.Method != "PATCH" || ch.URL.Path != "/v1/mensagens/"+guid+"/status" || ch.corpo != `{"status":3,"motivo":"exemplo"}` {
		t.Errorf("%s %s %s", ch.Method, ch.URL.Path, ch.corpo)
	}
}

func TestGUIDQueMudariaOCaminho(t *testing.T) {
	c, chamadas := cliente(t)
	for _, g := range []string{"", "..", "a/b", "a?x=1", "a#x", "%2e%2e", "abc\n"} {
		if _, err := c.Detalhe(t.Context(), g); err == nil || !strings.Contains(err.Error(), "guid inválido") {
			t.Errorf("Detalhe(%q): %v", g, err)
		}
		if _, err := c.AlterarStatus(t.Context(), g, MudancaStatus{Status: 2, Motivo: "x"}); err == nil {
			t.Errorf("AlterarStatus(%q) aceito", g)
		}
	}
	if len(*chamadas) != 0 {
		t.Errorf("chamadas: %d", len(*chamadas))
	}
}

func TestConsultarMontaFiltros(t *testing.T) {
	c, chamadas := cliente(t, resposta{200, `{"itens":[],"proximo_cursor":null}`})
	f := FiltrosConsulta{FiltrosComuns: periodo}
	f.Status = []Status{StatusAberto, StatusReprocessado}
	f.Limite = 10
	f.Origem = "a&b=c"
	if _, err := c.Consultar(t.Context(), f); err != nil {
		t.Fatal(err)
	}
	q := (*chamadas)[0].URL.Query()
	for nome, valor := range map[string]string{
		"status": "1,2", "limite": "10", "origem": "a&b=c",
		"de": "2000-01-01T00:00:00Z", "ate": "2000-01-02T00:00:00Z",
	} {
		if q.Get(nome) != valor {
			t.Errorf("%s = %q", nome, q.Get(nome))
		}
	}
	if len(q) != 5 {
		t.Errorf("parâmetros a mais: %v", q)
	}
}

func TestConsultarTodasSegueOCursor(t *testing.T) {
	p1 := resposta{200, `{"itens":[{"guid":"a"}],"proximo_cursor":"c2"}`}
	p2 := resposta{200, `{"itens":[{"guid":"b"}],"proximo_cursor":null}`}
	c, chamadas := cliente(t, p1, p2, p1, p2)
	f := FiltrosConsulta{FiltrosComuns: periodo}
	f.Status = []Status{StatusAberto}
	todas := c.ConsultarTodas(t.Context(), f)
	for range 2 { // percorrer de novo recomeça do início
		var guids []string
		for falha, err := range todas {
			if err != nil {
				t.Fatal(err)
			}
			guids = append(guids, falha.GUID)
		}
		if !reflect.DeepEqual(guids, []string{"a", "b"}) {
			t.Fatalf("guids: %v", guids)
		}
	}
	for i, cursor := range []string{"", "c2", "", "c2"} {
		q := (*chamadas)[i].URL.Query()
		if q.Get("cursor") != cursor || q.Get("status") != "1" {
			t.Errorf("chamada %d: %v", i, q)
		}
	}
}

func TestConsultarTodasParaNoErroENoBreak(t *testing.T) {
	c, chamadas := cliente(t,
		resposta{200, `{"itens":[{"guid":"a"},{"guid":"b"}],"proximo_cursor":"c2"}`},
		resposta{503, `{"erro":"indisponivel","mensagem":"x"}`},
	)
	for range c.ConsultarTodas(t.Context(), FiltrosConsulta{}) {
		break
	}
	if len(*chamadas) != 1 {
		t.Fatalf("chamadas depois do break: %d", len(*chamadas))
	}

	c, _ = cliente(t, resposta{503, `{"erro":"indisponivel","mensagem":"x"}`})
	var erros []error
	for _, err := range c.ConsultarTodas(t.Context(), FiltrosConsulta{}) {
		erros = append(erros, err)
	}
	var e *ErroAPI
	if len(erros) != 1 || !errors.As(erros[0], &e) || e.Erro != ErroIndisponivel {
		t.Errorf("erros: %v", erros)
	}
}

func TestCaminhosERespostas(t *testing.T) {
	c, chamadas := cliente(t,
		resposta{200, `{"guid":"` + guid + `","grupo":null,"particao":0,"headers":null,"historico":[{"status_anterior":null,"status_novo":1,"alterado_em":"2000-01-01T00:00:00-03:00"}]}`},
		resposta{200, `{"grupos":[{"total":2,"por_status":{"1":2}}]}`},
		resposta{200, `{"sistemas":[{"sistema":"sistema-exemplo","ultimo_contato_em":null}]}`},
	)
	d, err := c.Detalhe(t.Context(), guid)
	if err != nil || d.GUID != guid || d.Grupo != nil || d.Particao == nil || len(d.Historico) != 1 {
		t.Errorf("Detalhe: %+v %v", d, err)
	}
	g, err := c.Agrupadas(t.Context(), periodo)
	if err != nil || len(g) != 1 || g[0].PorStatus[StatusAberto] != 2 {
		t.Errorf("Agrupadas: %+v %v", g, err)
	}
	s, err := c.Sistemas(t.Context())
	if err != nil || len(s) != 1 || s[0].Sistema != "sistema-exemplo" || s[0].UltimoContatoEm != nil {
		t.Errorf("Sistemas: %+v %v", s, err)
	}
	for i, caminho := range []string{"/v1/mensagens/" + guid, "/v1/falhas-agrupadas", "/v1/sistemas"} {
		if ch := (*chamadas)[i]; ch.Method != "GET" || ch.URL.Path != caminho {
			t.Errorf("%s %s", ch.Method, ch.URL.Path)
		}
	}
}

func TestBatimento(t *testing.T) {
	c, chamadas := cliente(t, resposta{204, ""}, resposta{200, "<html>login</html>"})
	if err := c.Batimento(t.Context()); err != nil {
		t.Fatal(err)
	}
	ch := (*chamadas)[0]
	if ch.Method != "POST" || ch.corpo != "" || ch.Header.Get("Content-Type") != "" {
		t.Errorf("%s %q %v", ch.Method, ch.corpo, ch.Header)
	}
	var e *ErroAPI
	if err := c.Batimento(t.Context()); !errors.As(err, &e) || e.Status != 200 {
		t.Errorf("200 no batimento: %v", err)
	}
}

func TestErroDaAPI(t *testing.T) {
	c, _ := cliente(t, resposta{400, `{"erro":"validacao","mensagem":"Campos inválidos.","campos":[{"campo":"particao","problema":"obrigatório"}]}`})
	_, err := c.IncluirFalha(t.Context(), NovaFalha{})
	var e *ErroAPI
	if !errors.As(err, &e) {
		t.Fatal(err)
	}
	esperado := &ErroAPI{400, ErroValidacao, "Campos inválidos.", []CampoInvalido{{"particao", "obrigatório"}}}
	if !reflect.DeepEqual(e, esperado) {
		t.Errorf("%#v", e)
	}
}

func TestRespostaQueNaoEJSONViraInterno(t *testing.T) {
	c, _ := cliente(t, resposta{502, "<html>bad gateway</html>"}, resposta{200, "<html>login</html>"}, resposta{204, ""})
	for _, status := range []int{502, 200, 204} {
		_, err := c.Sistemas(t.Context())
		var e *ErroAPI
		if !errors.As(err, &e) || e.Status != status || e.Erro != ErroInterno {
			t.Errorf("%d: %v", status, err)
		}
	}
}

func TestNaoSegueRedirecionamento(t *testing.T) {
	destino := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) {
		t.Error("o redirecionamento foi seguido")
	}))
	defer destino.Close()
	for _, status := range []int{301, 302, 303, 307, 308} {
		origem := httptest.NewServer(http.RedirectHandler(destino.URL, status))
		c, err := Novo(Opcoes{URL: origem.URL, Chave: chave})
		if err != nil {
			t.Fatal(err)
		}
		_, err = c.IncluirFalha(t.Context(), NovaFalha{})
		var e *ErroAPI
		if !errors.As(err, &e) || e.Status != status {
			t.Errorf("%d: %v", status, err)
		}
		origem.Close()
	}
}

func TestTimeoutECancelamento(t *testing.T) {
	solta := make(chan struct{})
	srv := httptest.NewServer(http.HandlerFunc(func(http.ResponseWriter, *http.Request) { <-solta }))
	defer srv.Close()
	defer close(solta)

	c, err := Novo(Opcoes{URL: srv.URL, Chave: chave, Timeout: 50 * time.Millisecond})
	if err != nil {
		t.Fatal(err)
	}
	if err := c.Batimento(t.Context()); !errors.Is(err, context.DeadlineExceeded) {
		t.Errorf("timeout: %v", err)
	}
	ctx, cancelar := context.WithCancel(t.Context())
	cancelar()
	if err := c.Batimento(ctx); !errors.Is(err, context.Canceled) {
		t.Errorf("cancelamento: %v", err)
	}

	padrao, _ := Novo(Opcoes{URL: srv.URL, Chave: chave})
	if padrao.http.Timeout != 10*time.Second || padrao.http.Transport != nil {
		t.Errorf("padrão: %v %v", padrao.http.Timeout, padrao.http.Transport)
	}
}

func TestURL(t *testing.T) {
	for _, u := range []string{
		"https://zerodlq.exemplo.invalid", "https://zerodlq.exemplo.invalid/prefixo/",
		"HTTPS://zerodlq.exemplo.invalid", "http://localhost:8080", "http://127.0.0.1", "http://[::1]:8080",
	} {
		if _, err := Novo(Opcoes{URL: u, Chave: chave}); err != nil {
			t.Errorf("%q recusada: %v", u, err)
		}
	}
	for _, u := range []string{
		"", "zerodlq.exemplo.invalid", "https://", "https:zerodlq", "ftp://zerodlq.exemplo.invalid",
		"http://zerodlq.exemplo.invalid", "http://localhost.exemplo.invalid", "http://127.0.0.1.exemplo.invalid",
		"http://localhost@zerodlq.exemplo.invalid", "https://usuario:senha@zerodlq.exemplo.invalid",
		"https://zerodlq.exemplo.invalid?x=1", "https://zerodlq.exemplo.invalid?", "https://zerodlq.exemplo.invalid#x",
		"https://[::1", "https://" + chave + "@%zz",
	} {
		_, err := Novo(Opcoes{URL: u, Chave: chave})
		if err == nil {
			t.Errorf("%q aceita", u)
		} else if strings.Contains(err.Error(), chave) || strings.Contains(err.Error(), "senha") {
			t.Errorf("segredo no erro: %v", err)
		}
	}
}

func TestChaveNaoAparece(t *testing.T) {
	if _, err := Novo(Opcoes{URL: "https://zerodlq.exemplo.invalid"}); err == nil {
		t.Error("chave vazia aceita")
	}
	if _, err := Novo(Opcoes{URL: "https://zerodlq.exemplo.invalid", Chave: chave + "\n"}); err == nil || strings.Contains(err.Error(), chave) {
		t.Errorf("chave com quebra de linha: %v", err)
	}

	srv := httptest.NewServer(nil)
	srv.Close() // conexão recusada
	o := Opcoes{URL: srv.URL, Chave: chave}
	c, err := Novo(o)
	if err != nil {
		t.Fatal(err)
	}
	erroDeRede := c.Batimento(t.Context())
	if erroDeRede == nil {
		t.Fatal("esperava erro de rede")
	}
	embrulhado := struct {
		c Cliente
		p *Cliente
	}{*c, c}
	textos := []string{erroDeRede.Error()}
	for _, valor := range []any{c, *c, o, &o, embrulhado, erroDeRede} {
		for _, verbo := range []string{"%v", "%+v", "%#v", "%s", "%q", "%d", "%x"} {
			textos = append(textos, fmt.Sprintf(verbo, valor))
		}
		j, _ := json.Marshal(valor)
		textos = append(textos, string(j))
	}
	for _, texto := range textos {
		if strings.Contains(texto, chave) || strings.Contains(texto, fmt.Sprintf("%x", chave)) {
			t.Errorf("a chave apareceu: %s", texto)
		}
	}
}

// A API recusa fração em nanossegundos, que time.Now() traz no Linux.
func TestDatasVaoComMicrossegundos(t *testing.T) {
	c, chamadas := cliente(t,
		resposta{201, `{"guid":"` + guid + `","registrado_em":"2000-01-01T00:00:00Z","status":1}`},
		resposta{200, `{"itens":[],"proximo_cursor":null}`})
	d := time.Date(2000, 1, 1, 0, 0, 0, 123456789, time.UTC)
	if _, err := c.IncluirFalha(t.Context(), NovaFalha{TipoOrigem: TipoJob, OcorridoEm: d}); err != nil {
		t.Fatal(err)
	}
	if _, err := c.Consultar(t.Context(), FiltrosConsulta{FiltrosComuns: FiltrosComuns{De: d, Ate: d}}); err != nil {
		t.Fatal(err)
	}
	const esperado = "2000-01-01T00:00:00.123456Z"
	if corpo := (*chamadas)[0].corpo; !strings.Contains(corpo, `"ocorrido_em":"`+esperado+`"`) {
		t.Errorf("corpo: %s", corpo)
	}
	q := (*chamadas)[1].URL.Query()
	if q.Get("de") != esperado || q.Get("ate") != esperado {
		t.Errorf("query: %v", q)
	}
}

const corpoResumo = `{"intervalo":"%s","de":"2000-01-01T00:00:00Z","ate":"2000-01-02T00:00:00Z",
"serie":[{"inicio":"2000-01-01T00:00:00Z","total":3},{"inicio":"2000-01-01T01:00:00Z","total":0}],
"total":3,"total_anterior":1,
"por_sistema":[{"sistema":"sistema-exemplo","total":3}],
"por_classe":[{"erro_classe":"sem classe","total":3}],
"por_tipo":[{"tipo_origem":"kafka","total":3}],
"abertas":{"calculado_em":%s,"total":2,"sem_responsavel":1,
"por_idade":[{"faixa":"1h","s1":1,"s2":0},{"faixa":"24h","s1":0,"s2":1},{"faixa":"7d","s1":0,"s2":0},{"faixa":"mais","s1":0,"s2":0}]}}`

func TestResumo(t *testing.T) {
	c, chamadas := cliente(t,
		resposta{200, fmt.Sprintf(corpoResumo, "hora", "null")},
		resposta{200, fmt.Sprintf(corpoResumo, "minuto", `"2000-01-01T00:00:30Z"`)},
		resposta{200, fmt.Sprintf(corpoResumo, "dia", "null")})
	f := FiltrosResumo{De: periodo.De, Ate: periodo.Ate}
	r, err := c.Resumo(t.Context(), f)
	if err != nil {
		t.Fatal(err)
	}
	if r.Intervalo != IntervaloHora || !r.De.Equal(periodo.De) || !r.Ate.Equal(periodo.Ate) ||
		len(r.Serie) != 2 || r.Serie[1].Total != 0 || r.Total != 3 || r.TotalAnterior != 1 ||
		r.PorSistema[0] != (TotalSistema{"sistema-exemplo", 3}) ||
		r.PorClasse[0] != (TotalClasse{"sem classe", 3}) ||
		r.PorTipo[0] != (TotalTipoOrigem{TipoKafka, 3}) {
		t.Errorf("resumo: %+v", r)
	}
	if a := r.Abertas; a.CalculadoEm != nil || a.Total != 2 || a.SemResponsavel != 1 ||
		len(a.PorIdade) != 4 || a.PorIdade[1] != (FaixaIdade{"24h", 0, 1}) {
		t.Errorf("abertas: %+v", a)
	}
	ch := (*chamadas)[0]
	if ch.Method != "GET" || ch.URL.Path != "/v1/resumo" || ch.Header.Get("Authorization") != "Bearer "+chave {
		t.Errorf("%s %s %v", ch.Method, ch.URL.Path, ch.Header)
	}
	if q := ch.URL.Query(); len(q) != 2 || q.Get("de") != "2000-01-01T00:00:00Z" || q.Get("ate") != "2000-01-02T00:00:00Z" {
		t.Errorf("query: %v", q)
	}

	r, err = c.Resumo(t.Context(), f)
	if err != nil || r.Intervalo != IntervaloMinuto || r.Abertas.CalculadoEm == nil ||
		!r.Abertas.CalculadoEm.Equal(time.Date(2000, 1, 1, 0, 0, 30, 0, time.UTC)) {
		t.Errorf("calculado_em: %+v %v", r.Abertas, err)
	}
	if r, err = c.Resumo(t.Context(), f); err != nil || r.Intervalo != IntervaloDia {
		t.Errorf("dia: %+v %v", r, err)
	}
}

func TestResumoFiltrosESemStatusNemLimite(t *testing.T) {
	c, chamadas := cliente(t, resposta{200, fmt.Sprintf(corpoResumo, "hora", "null")})
	d := time.Date(2000, 1, 1, 0, 0, 0, 123456789, time.UTC)
	_, err := c.Resumo(t.Context(), FiltrosResumo{De: d, Ate: d.Add(time.Hour), TipoOrigem: TipoKafka, Sistema: "sistema-exemplo"})
	if err != nil {
		t.Fatal(err)
	}
	q := (*chamadas)[0].URL.Query()
	esperado := map[string][]string{
		"de":          {"2000-01-01T00:00:00.123456Z"},
		"ate":         {"2000-01-01T01:00:00.123456Z"},
		"tipo_origem": {"kafka"},
		"sistema":     {"sistema-exemplo"},
	}
	if !reflect.DeepEqual(map[string][]string(q), esperado) {
		t.Errorf("query: %v", q)
	}
}

func TestResumoErros(t *testing.T) {
	c, chamadas := cliente(t,
		resposta{503, `{"erro":"consulta_pesada","mensagem":"A consulta passou do tempo."}`},
		resposta{400, `{"erro":"validacao","mensagem":"Campos inválidos.","campos":[{"campo":"de","problema":"obrigatório"}]}`})
	var e *ErroAPI
	_, err := c.Resumo(t.Context(), FiltrosResumo{De: periodo.De, Ate: periodo.Ate})
	if !errors.As(err, &e) || e.Status != 503 || e.Erro != ErroConsultaPesada || e.Mensagem == "" {
		t.Errorf("503: %#v", err)
	}
	_, err = c.Resumo(t.Context(), FiltrosResumo{})
	if !errors.As(err, &e) || e.Status != 400 || e.Erro != ErroValidacao || e.Campos[0].Campo != "de" {
		t.Errorf("400: %#v", err)
	}
	if n := len(*chamadas); n != 2 { // sem repetição automática
		t.Errorf("%d chamadas", n)
	}
}
