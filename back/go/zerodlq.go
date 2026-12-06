// Package zerodlq é o cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
//
// Uso apenas no servidor: a chave nunca pode ir para o navegador ou aplicativo.
package zerodlq

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"iter"
	"net/http"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
)

// Status de uma falha.
type Status int

// Valores de Status.
const (
	StatusAberto       Status = 1
	StatusReprocessado Status = 2
	StatusFechado      Status = 3
	StatusCancelado    Status = 4
)

// TipoOrigem é o tipo do sistema de origem.
type TipoOrigem string

// Valores de TipoOrigem.
const (
	TipoKafka      TipoOrigem = "kafka"
	TipoMensageria TipoOrigem = "mensageria"
	TipoAPI        TipoOrigem = "api"
	TipoSQL        TipoOrigem = "sql"
	TipoJob        TipoOrigem = "job"
)

// NovaFalha é o corpo de IncluirFalha. Campos opcionais com valor zero não são enviados;
// os numéricos são ponteiros porque 0 é um valor válido (use Num).
//
// Por tipo, validado pela API: kafka exige Grupo, Particao e OffsetOrigem; os demais não
// aceitam Particao nem OffsetOrigem; api, sql e job exigem IDOrigem.
type NovaFalha struct {
	TipoOrigem     TipoOrigem        `json:"tipo_origem"`
	Origem         string            `json:"origem"`
	Grupo          string            `json:"grupo,omitempty"`
	Particao       *int64            `json:"particao,omitempty"`
	OffsetOrigem   *int64            `json:"offset_origem,omitempty"`
	IDOrigem       string            `json:"id_origem,omitempty"`
	Chave          string            `json:"chave,omitempty"`
	Mensagem       string            `json:"mensagem"`
	MensagemBase64 bool              `json:"mensagem_base64,omitempty"`
	Headers        map[string]string `json:"headers,omitempty"`
	ErroClasse     string            `json:"erro_classe,omitempty"`
	ErroMensagem   string            `json:"erro_mensagem"`
	StackTrace     string            `json:"stack_trace,omitempty"`
	Tentativas     *int64            `json:"tentativas,omitempty"`
	OcorridoEm     time.Time         `json:"ocorrido_em,omitzero"`
	CorrelationID  string            `json:"correlation_id,omitempty"`
	Responsavel    string            `json:"responsavel,omitempty"`
}

// Num devolve o ponteiro de um número, para os campos opcionais de NovaFalha.
func Num(n int64) *int64 { return &n }

// FalhaIncluida é a resposta de IncluirFalha.
type FalhaIncluida struct {
	GUID         string    `json:"guid"`
	RegistradoEm time.Time `json:"registrado_em"`
	Status       Status    `json:"status"`
}

// MudancaStatus é o corpo de AlterarStatus.
type MudancaStatus struct {
	Status  Status `json:"status"`
	Motivo  string `json:"motivo"`
	Usuario string `json:"usuario,omitempty"`
}

// StatusAlterado é a resposta de AlterarStatus.
type StatusAlterado struct {
	GUID           string    `json:"guid"`
	StatusAnterior Status    `json:"status_anterior"`
	Status         Status    `json:"status"`
	AlteradoEm     time.Time `json:"alterado_em"`
}

// Falha é um item da consulta. Campos que a API devolve como null são ponteiros.
type Falha struct {
	GUID          string     `json:"guid"`
	RegistradoEm  time.Time  `json:"registrado_em"`
	Sistema       string     `json:"sistema"`
	TipoOrigem    TipoOrigem `json:"tipo_origem"`
	Origem        string     `json:"origem"`
	Grupo         *string    `json:"grupo"`
	Particao      *int64     `json:"particao"`
	OffsetOrigem  *int64     `json:"offset_origem"`
	IDOrigem      *string    `json:"id_origem"`
	ErroClasse    *string    `json:"erro_classe"`
	ErroMensagem  string     `json:"erro_mensagem"`
	Tentativas    *int64     `json:"tentativas"`
	OcorridoEm    *time.Time `json:"ocorrido_em"`
	CorrelationID *string    `json:"correlation_id"`
	Responsavel   *string    `json:"responsavel"`
	Assinatura    string     `json:"assinatura"`
	Status        Status     `json:"status"`
}

// Historico é uma mudança de status.
type Historico struct {
	StatusAnterior     *Status   `json:"status_anterior"`
	StatusNovo         Status    `json:"status_novo"`
	Motivo             *string   `json:"motivo"`
	AlteradoPorSistema *string   `json:"alterado_por_sistema"`
	AlteradoPorUsuario *string   `json:"alterado_por_usuario"`
	AlteradoEm         time.Time `json:"alterado_em"`
}

// FalhaDetalhe é a falha com payload e histórico.
type FalhaDetalhe struct {
	Falha
	Chave          *string           `json:"chave"`
	Mensagem       string            `json:"mensagem"`
	MensagemBase64 bool              `json:"mensagem_base64"`
	Headers        map[string]string `json:"headers"`
	StackTrace     *string           `json:"stack_trace"`
	Historico      []Historico       `json:"historico"`
}

// FiltrosComuns vale para Consultar e Agrupadas. Campos com valor zero não são enviados.
type FiltrosComuns struct {
	De         time.Time // início do período, inclusivo
	Ate        time.Time // fim, exclusivo; janela de até 31 dias
	Status     []Status
	TipoOrigem TipoOrigem
	Sistema    string // só vale para a chave do painel
	Limite     int    // 1 a 200, padrão 50
}

// FiltrosConsulta são os filtros de Consultar.
type FiltrosConsulta struct {
	FiltrosComuns
	Origem        string
	Grupo         string
	ErroClasse    string
	IDOrigem      string
	CorrelationID string
	Assinatura    string
	Cursor        string
}

// Pagina é uma página da consulta. ProximoCursor é nil na última.
type Pagina struct {
	Itens         []Falha `json:"itens"`
	ProximoCursor *string `json:"proximo_cursor"`
}

// Grupo reúne falhas de mesma causa.
type Grupo struct {
	Assinatura          string           `json:"assinatura"`
	Sistema             string           `json:"sistema"`
	Origem              *string          `json:"origem"`
	ErroClasse          *string          `json:"erro_classe"`
	ExemploErroMensagem *string          `json:"exemplo_erro_mensagem"`
	Total               int64            `json:"total"`
	PorStatus           map[Status]int64 `json:"por_status"`
	PrimeiroRegistro    time.Time        `json:"primeiro_registro"`
	UltimoRegistro      time.Time        `json:"ultimo_registro"`
}

// Intervalo é a largura dos baldes da série do Resumo.
type Intervalo string

// Valores de Intervalo.
const (
	IntervaloMinuto Intervalo = "minuto"
	IntervaloHora   Intervalo = "hora"
	IntervaloDia    Intervalo = "dia"
)

// FiltrosResumo são os filtros de Resumo. De e Ate são obrigatórios; Status e Limite não
// existem nesta rota. Campos opcionais com valor zero não são enviados.
type FiltrosResumo struct {
	De         time.Time // início do período
	Ate        time.Time // fim do período
	TipoOrigem TipoOrigem
	Sistema    string // só vale para a chave do painel
}

// Resumo é a resposta de Resumo. De e Ate são a janela efetiva, que pode diferir da pedida.
type Resumo struct {
	Intervalo     Intervalo         `json:"intervalo"`
	De            time.Time         `json:"de"`
	Ate           time.Time         `json:"ate"`
	Serie         []BaldeResumo     `json:"serie"`
	Total         int64             `json:"total"`
	TotalAnterior int64             `json:"total_anterior"`
	PorSistema    []TotalSistema    `json:"por_sistema"`
	PorClasse     []TotalClasse     `json:"por_classe"`
	PorTipo       []TotalTipoOrigem `json:"por_tipo"`
	Abertas       Abertas           `json:"abertas"`
}

// BaldeResumo é um ponto da série.
type BaldeResumo struct {
	Inicio time.Time `json:"inicio"`
	Total  int64     `json:"total"`
}

// TotalSistema é o total de um sistema.
type TotalSistema struct {
	Sistema string `json:"sistema"`
	Total   int64  `json:"total"`
}

// TotalClasse é o total de uma classe de erro; a ausência de classe vem como "sem classe".
type TotalClasse struct {
	ErroClasse string `json:"erro_classe"`
	Total      int64  `json:"total"`
}

// TotalTipoOrigem é o total de um tipo de origem.
type TotalTipoOrigem struct {
	TipoOrigem TipoOrigem `json:"tipo_origem"`
	Total      int64      `json:"total"`
}

// Abertas é a situação atual das falhas em status 1 e 2; ignora De e Ate.
type Abertas struct {
	CalculadoEm    *time.Time   `json:"calculado_em"` // nil até o primeiro cálculo
	Total          int64        `json:"total"`
	SemResponsavel int64        `json:"sem_responsavel"`
	PorIdade       []FaixaIdade `json:"por_idade"`
}

// FaixaIdade conta as abertas por status em uma faixa de idade: "1h", "24h", "7d" ou "mais".
type FaixaIdade struct {
	Faixa string `json:"faixa"`
	S1    int64  `json:"s1"`
	S2    int64  `json:"s2"`
}

// Sistema é um sistema com chave ativa.
type Sistema struct {
	Sistema         string     `json:"sistema"`
	UltimoContatoEm *time.Time `json:"ultimo_contato_em"`
}

// CodigoErro é o código de erro da API.
type CodigoErro string

// Valores de CodigoErro.
const (
	ErroValidacao         CodigoErro = "validacao"
	ErroNaoAutenticado    CodigoErro = "nao_autenticado"
	ErroNaoEncontrada     CodigoErro = "nao_encontrada"
	ErroTransicaoInvalida CodigoErro = "transicao_invalida"
	ErroMuitoGrande       CodigoErro = "muito_grande"
	ErroTipoNaoSuportado  CodigoErro = "tipo_nao_suportado"
	ErroIndisponivel      CodigoErro = "indisponivel"
	ErroConsultaPesada    CodigoErro = "consulta_pesada" // 503: período grande demais; reduza ou filtre um sistema
	ErroInterno           CodigoErro = "interno"
)

// CampoInvalido detalha um erro de validação.
type CampoInvalido struct {
	Campo    string `json:"campo"`
	Problema string `json:"problema"`
}

// ErroAPI é uma resposta de erro ou inesperada. Falha de rede e timeout saem como o erro
// nativo de net/http.
type ErroAPI struct {
	Status   int             `json:"-"` // status HTTP
	Erro     CodigoErro      `json:"erro"`
	Mensagem string          `json:"mensagem"`
	Campos   []CampoInvalido `json:"campos"`
}

func (e *ErroAPI) Error() string {
	return fmt.Sprintf("zerodlq: %s (HTTP %d): %s", e.Erro, e.Status, e.Mensagem)
}

// Opcoes configura o cliente.
type Opcoes struct {
	// URL da instalação, por exemplo https://zerodlq.exemplo.invalid.
	URL string
	// Chave zdlq_... do sistema. Leia de variável de ambiente ou cofre.
	Chave string `json:"-"`
	// Timeout por requisição. Zero ou negativo: 10 s.
	Timeout time.Duration
}

// Format impede que a chave apareça ao imprimir as opções.
func (o Opcoes) Format(f fmt.State, _ rune) {
	fmt.Fprintf(f, "{URL:%s Chave:[oculta] Timeout:%s}", o.URL, o.Timeout)
}

// Cliente fala com a API v1. Pode ser usado por várias goroutines.
type Cliente struct {
	url  string
	http *http.Client
	// A chave fica presa na função: fmt imprime campos não exportados, mas não o que ela captura.
	autorizar func(*http.Request)
}

// Novo valida as opções e cria o cliente.
func Novo(o Opcoes) (*Cliente, error) {
	base, err := validarURL(o.URL)
	if err != nil {
		return nil, err
	}
	if o.Chave == "" {
		return nil, errors.New("zerodlq: informe a chave")
	}
	if strings.IndexFunc(o.Chave, func(r rune) bool { return r <= ' ' || r > '~' }) >= 0 {
		return nil, errors.New("zerodlq: a chave tem espaço, quebra de linha ou caractere inválido")
	}
	if o.Timeout <= 0 {
		o.Timeout = 10 * time.Second
	}
	autorizacao := "Bearer " + o.Chave
	return &Cliente{
		url:       base,
		autorizar: func(r *http.Request) { r.Header.Set("Authorization", autorizacao) },
		// Transport nil: TLS padrão do runtime, sem configuração própria.
		http: &http.Client{
			Timeout: o.Timeout,
			// Não segue redirecionamento: o 3xx vira ErroAPI.
			CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
		},
	}, nil
}

// As mensagens não repetem a URL recebida: ela pode conter segredo colado por engano.
func validarURL(texto string) (string, error) {
	u, err := url.Parse(texto)
	if err != nil || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.ForceQuery || u.Fragment != "" {
		return "", errors.New("zerodlq: url inválida (esperado https://endereco)")
	}
	switch host := strings.ToLower(u.Hostname()); {
	case u.Scheme == "https":
	case u.Scheme == "http" && (host == "localhost" || host == "127.0.0.1" || host == "::1"):
	default:
		return "", errors.New("zerodlq: use https:// (http:// só para localhost, 127.0.0.1 e [::1])")
	}
	return strings.TrimRight(u.String(), "/"), nil
}

// IncluirFalha registra uma falha. Não é repetida automaticamente: a API aceita duplicata.
func (c *Cliente) IncluirFalha(ctx context.Context, falha NovaFalha) (FalhaIncluida, error) {
	var r FalhaIncluida
	falha.OcorridoEm = falha.OcorridoEm.Truncate(time.Microsecond)
	err := c.requisitar(ctx, http.MethodPost, "/v1/mensagens", falha, &r)
	return r, err
}

// AlterarStatus altera somente o status.
func (c *Cliente) AlterarStatus(ctx context.Context, guid string, mudanca MudancaStatus) (StatusAlterado, error) {
	var r StatusAlterado
	if err := validarGUID(guid); err != nil {
		return r, err
	}
	err := c.requisitar(ctx, http.MethodPatch, "/v1/mensagens/"+guid+"/status", mudanca, &r)
	return r, err
}

// Consultar devolve uma página. Para percorrer todas, use ConsultarTodas.
func (c *Cliente) Consultar(ctx context.Context, f FiltrosConsulta) (Pagina, error) {
	q := f.FiltrosComuns.valores()
	for nome, valor := range map[string]string{
		"origem":         f.Origem,
		"grupo":          f.Grupo,
		"erro_classe":    f.ErroClasse,
		"id_origem":      f.IDOrigem,
		"correlation_id": f.CorrelationID,
		"assinatura":     f.Assinatura,
		"cursor":         f.Cursor,
	} {
		if valor != "" {
			q.Set(nome, valor)
		}
	}
	var r Pagina
	err := c.requisitar(ctx, http.MethodGet, "/v1/mensagens?"+q.Encode(), nil, &r)
	return r, err
}

// ConsultarTodas percorre o cursor. Um erro encerra a sequência e vem como último par.
func (c *Cliente) ConsultarTodas(ctx context.Context, filtros FiltrosConsulta) iter.Seq2[Falha, error] {
	return func(yield func(Falha, error) bool) {
		f := filtros // cópia: percorrer de novo recomeça do início
		for {
			pagina, err := c.Consultar(ctx, f)
			if err != nil {
				yield(Falha{}, err)
				return
			}
			for _, item := range pagina.Itens {
				if !yield(item, nil) {
					return
				}
			}
			if pagina.ProximoCursor == nil || *pagina.ProximoCursor == "" {
				return
			}
			f.Cursor = *pagina.ProximoCursor
		}
	}
}

// Detalhe devolve payload, headers, stack trace e histórico.
func (c *Cliente) Detalhe(ctx context.Context, guid string) (FalhaDetalhe, error) {
	var r FalhaDetalhe
	if err := validarGUID(guid); err != nil {
		return r, err
	}
	err := c.requisitar(ctx, http.MethodGet, "/v1/mensagens/"+guid, nil, &r)
	return r, err
}

// Agrupadas devolve as causas que mais se repetem no período.
func (c *Cliente) Agrupadas(ctx context.Context, f FiltrosComuns) ([]Grupo, error) {
	var r struct {
		Grupos []Grupo `json:"grupos"`
	}
	err := c.requisitar(ctx, http.MethodGet, "/v1/falhas-agrupadas?"+f.valores().Encode(), nil, &r)
	return r.Grupos, err
}

// Resumo devolve totais e série de chegadas no período e a situação atual das abertas.
// Período grande pode dar ErroConsultaPesada (503); repetir a mesma chamada não ajuda.
func (c *Cliente) Resumo(ctx context.Context, f FiltrosResumo) (Resumo, error) {
	q := FiltrosComuns{De: f.De, Ate: f.Ate, TipoOrigem: f.TipoOrigem, Sistema: f.Sistema}.valores()
	var r Resumo
	err := c.requisitar(ctx, http.MethodGet, "/v1/resumo?"+q.Encode(), nil, &r)
	return r, err
}

// Batimento avisa que o processo está vivo.
func (c *Cliente) Batimento(ctx context.Context) error {
	return c.requisitar(ctx, http.MethodPost, "/v1/batimento", nil, nil)
}

// Sistemas devolve o último contato de cada sistema que a chave enxerga.
func (c *Cliente) Sistemas(ctx context.Context) ([]Sistema, error) {
	var r struct {
		Sistemas []Sistema `json:"sistemas"`
	}
	err := c.requisitar(ctx, http.MethodGet, "/v1/sistemas", nil, &r)
	return r.Sistemas, err
}

// saida nil significa que a resposta esperada é 204.
func (c *Cliente) requisitar(ctx context.Context, metodo, caminho string, corpo, saida any) error {
	var leitor io.Reader
	if corpo != nil {
		b, err := json.Marshal(corpo)
		if err != nil {
			return fmt.Errorf("zerodlq: corpo da requisição: %w", err)
		}
		leitor = bytes.NewReader(b)
	}
	req, err := http.NewRequestWithContext(ctx, metodo, c.url+caminho, leitor)
	if err != nil {
		return err
	}
	c.autorizar(req)
	req.Header.Set("Accept", "application/json")
	if corpo != nil {
		req.Header.Set("Content-Type", "application/json")
	}

	resp, err := c.http.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if saida == nil && resp.StatusCode == http.StatusNoContent {
		return nil
	}
	texto, err := io.ReadAll(resp.Body)
	if err != nil {
		return err
	}

	ok := resp.StatusCode >= 200 && resp.StatusCode < 300
	if ok && saida != nil && json.Unmarshal(texto, saida) == nil {
		return nil
	}
	e := &ErroAPI{}
	if !ok {
		_ = json.Unmarshal(texto, e) // corpo que não é JSON (proxy, página de erro) fica como interno
	}
	e.Status = resp.StatusCode
	if e.Erro == "" {
		e.Erro = ErroInterno
	}
	if e.Mensagem == "" {
		e.Mensagem = fmt.Sprintf("Resposta inesperada (HTTP %d)", resp.StatusCode)
	}
	return e
}

var formatoGUID = regexp.MustCompile(`^[0-9a-fA-F-]+$`)

// Impede que um valor vindo de fora mude o caminho da requisição.
func validarGUID(guid string) error {
	if !formatoGUID.MatchString(guid) {
		return errors.New("zerodlq: guid inválido")
	}
	return nil
}

// A API recusa fração em nanossegundos, que time.Now() pode trazer.
func data(t time.Time) string {
	return t.Truncate(time.Microsecond).Format(time.RFC3339Nano)
}

func (f FiltrosComuns) valores() url.Values {
	q := url.Values{}
	if !f.De.IsZero() {
		q.Set("de", data(f.De))
	}
	if !f.Ate.IsZero() {
		q.Set("ate", data(f.Ate))
	}
	if len(f.Status) > 0 {
		lista := make([]string, len(f.Status))
		for i, s := range f.Status {
			lista[i] = strconv.Itoa(int(s))
		}
		q.Set("status", strings.Join(lista, ","))
	}
	if f.TipoOrigem != "" {
		q.Set("tipo_origem", string(f.TipoOrigem))
	}
	if f.Sistema != "" {
		q.Set("sistema", f.Sistema)
	}
	if f.Limite != 0 {
		q.Set("limite", strconv.Itoa(f.Limite))
	}
	return q
}
