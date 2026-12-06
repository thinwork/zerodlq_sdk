using System.Net;
using System.Text;
using System.Text.Json;
using Xunit;

namespace ZeroDLQ.Tests;

public class ZeroDLQClientTests
{
    private const string Chave = "zdlq_xxxxxxxx";
    private const string Url = "https://api.exemplo.invalid";
    private static readonly Guid Id = new("00000000-0000-0000-0000-000000000abc");
    private static readonly DateTimeOffset De = new(2000, 1, 1, 0, 0, 0, TimeSpan.Zero);
    private static readonly DateTimeOffset Ate = new(2000, 1, 2, 0, 0, 0, TimeSpan.FromHours(-3));

    private sealed record Chamada(HttpMethod Metodo, Uri Url, string? Autorizacao, string? TipoConteudo, string? Corpo);

    private sealed class Falso(params (int Status, string? Corpo)[] respostas) : HttpMessageHandler
    {
        private readonly Queue<(int Status, string? Corpo)> _respostas = new(respostas);
        public List<Chamada> Chamadas { get; } = [];

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage r, CancellationToken ct)
        {
            Chamadas.Add(new Chamada(
                r.Method,
                r.RequestUri!,
                r.Headers.Authorization?.ToString(),
                r.Content?.Headers.ContentType?.ToString(),
                r.Content is null ? null : await r.Content.ReadAsStringAsync(ct)));
            var (status, corpo) = _respostas.Dequeue();
            var resposta = new HttpResponseMessage((HttpStatusCode)status);
            if (corpo is not null) resposta.Content = new StringContent(corpo, Encoding.UTF8);
            return resposta;
        }
    }

    private static (ZeroDLQClient Api, Falso Falso) Cliente(params (int, string?)[] respostas)
    {
        var falso = new Falso(respostas);
        return (new ZeroDLQClient(Url + "/", Chave, falso), falso);
    }

    private static string FalhaJson(Guid guid) => $$"""
        {"guid":"{{guid}}","registrado_em":"2000-01-01T00:00:00Z","sistema":"sistema-exemplo","tipo_origem":"kafka",
         "origem":"exemplo.pedidos","grupo":"grupo-exemplo","particao":0,"offset_origem":9000000000,"id_origem":null,
         "erro_classe":null,"erro_mensagem":"exemplo","tentativas":null,"ocorrido_em":null,"correlation_id":null,
         "responsavel":null,"assinatura":"abc123","status":1}
        """;

    private static NovaFalha Falha() => new()
    {
        TipoOrigem = TipoOrigem.Job,
        Origem = "job-exemplo",
        IdOrigem = "execucao-000",
        Mensagem = """{"a":"ção"}""",
        ErroMensagem = "exemplo",
    };

    private static FiltrosConsulta Periodo() => new() { De = De, Ate = Ate };

    private static Dictionary<string, string> Busca(Uri url) => url.Query.TrimStart('?').Split('&')
        .Select(p => p.Split('='))
        .ToDictionary(p => p[0], p => Uri.UnescapeDataString(p[1]));

    [Fact]
    public async Task IncluirFalha_envia_POST_autenticado_so_com_os_campos_preenchidos()
    {
        var (api, falso) = Cliente((201, $$"""{"guid":"{{Id}}","registrado_em":"2000-01-01T00:00:00Z","status":1}"""));

        var r = await api.IncluirFalhaAsync(Falha() with { MensagemBase64 = false, Headers = new Dictionary<string, string> { ["X-Exemplo"] = "1" } });

        Assert.Equal(Id, r.Guid);
        Assert.Equal(Status.Aberto, r.Status);
        Assert.Equal(De, r.RegistradoEm);
        var c = Assert.Single(falso.Chamadas);
        Assert.Equal(HttpMethod.Post, c.Metodo);
        Assert.Equal(Url + "/v1/mensagens", c.Url.AbsoluteUri);
        Assert.Equal("Bearer " + Chave, c.Autorizacao);
        Assert.Equal("application/json", c.TipoConteudo);
        // Nomes do contrato, nulos omitidos e aspas sem " (o corpo tem limite de 1 MB).
        Assert.Equal(
            """{"tipo_origem":"job","origem":"job-exemplo","id_origem":"execucao-000","mensagem":"{\"a\":\"ção\"}","mensagem_base64":false,"headers":{"X-Exemplo":"1"},"erro_mensagem":"exemplo"}""",
            c.Corpo);
    }

    [Fact]
    public async Task AlterarStatus_envia_PATCH_no_caminho_do_guid()
    {
        var (api, falso) = Cliente((200, $$"""{"guid":"{{Id}}","status_anterior":1,"status":3,"alterado_em":"2000-01-01T00:00:00Z"}"""));

        var r = await api.AlterarStatusAsync(Id, new MudancaStatus { Status = Status.Fechado, Motivo = "exemplo" });

        Assert.Equal(Status.Aberto, r.StatusAnterior);
        Assert.Equal(Status.Fechado, r.Status);
        var c = Assert.Single(falso.Chamadas);
        Assert.Equal(HttpMethod.Patch, c.Metodo);
        Assert.Equal($"{Url}/v1/mensagens/{Id}/status", c.Url.AbsoluteUri);
        Assert.Equal("""{"status":3,"motivo":"exemplo"}""", c.Corpo);
    }

    [Fact]
    public async Task Consultar_monta_os_filtros_e_omite_os_vazios()
    {
        var (api, falso) = Cliente((200, """{"itens":[],"proximo_cursor":null}"""));

        await api.ConsultarAsync(Periodo() with
        {
            Status = [Status.Aberto, Status.Reprocessado],
            TipoOrigem = TipoOrigem.Mensageria,
            Limite = 10,
            Origem = "a b&c=1",
            Grupo = "",
        });

        var c = Assert.Single(falso.Chamadas);
        Assert.Equal(HttpMethod.Get, c.Metodo);
        Assert.Null(c.Corpo);
        Assert.Equal("/v1/mensagens", c.Url.AbsolutePath);
        var busca = Busca(c.Url);
        Assert.Equal(["ate", "de", "limite", "origem", "status", "tipo_origem"], busca.Keys.Order());
        Assert.Equal("1,2", busca["status"]);
        Assert.Equal("mensageria", busca["tipo_origem"]);
        Assert.Equal("10", busca["limite"]);
        Assert.Equal("a b&c=1", busca["origem"]);
        Assert.Equal(Ate, DateTimeOffset.Parse(busca["ate"], System.Globalization.CultureInfo.InvariantCulture));
        // O + do fuso vai codificado; solto, viraria espaço no servidor.
        Assert.Contains("de=2000-01-01T00%3A00%3A00.0000000%2B00%3A00", c.Url.Query);
    }

    [Fact]
    public async Task ConsultarTodas_segue_o_cursor_mantendo_os_filtros()
    {
        var (a, b) = (Guid.NewGuid(), Guid.NewGuid());
        var (api, falso) = Cliente(
            (200, $$"""{"itens":[{{FalhaJson(a)}}],"proximo_cursor":"c2"}"""),
            (200, $$"""{"itens":[{{FalhaJson(b)}}],"proximo_cursor":null}"""));

        var falhas = new List<Falha>();
        await foreach (var f in api.ConsultarTodasAsync(Periodo() with { Status = [Status.Aberto] })) falhas.Add(f);

        Assert.Equal([a, b], falhas.Select(f => f.Guid));
        Assert.Equal(TipoOrigem.Kafka, falhas[0].TipoOrigem);
        Assert.Equal(9000000000, falhas[0].OffsetOrigem);
        Assert.Null(falhas[0].IdOrigem);
        var segunda = Busca(falso.Chamadas[1].Url);
        Assert.Equal("c2", segunda["cursor"]);
        Assert.Equal("1", segunda["status"]);
    }

    [Fact]
    public async Task Detalhe_agrupadas_e_sistemas_usam_os_caminhos_do_contrato()
    {
        var detalhe = FalhaJson(Id).TrimEnd().TrimEnd('}') + """
            ,"chave":null,"mensagem":"m","mensagem_base64":false,"headers":{"X-Exemplo":"1"},"stack_trace":null,
            "historico":[{"status_anterior":null,"status_novo":1,"motivo":null,"alterado_por_sistema":null,"alterado_por_usuario":null,"alterado_em":"2000-01-01T00:00:00Z"}]}
            """;
        var (api, falso) = Cliente(
            (200, detalhe),
            (200, """{"grupos":[{"assinatura":"abc123","sistema":"sistema-exemplo","origem":null,"erro_classe":null,"exemplo_erro_mensagem":"e","total":2,"por_status":{"1":2},"primeiro_registro":"2000-01-01T00:00:00Z","ultimo_registro":"2000-01-01T00:00:00Z"}]}"""),
            (200, """{"sistemas":[{"sistema":"sistema-exemplo","ultimo_contato_em":null}]}"""));

        var d = await api.DetalheAsync(Id);
        var grupos = await api.AgrupadasAsync(new FiltrosConsulta { De = De, Ate = Ate, Origem = "não vale em agrupadas" });
        var sistemas = await api.SistemasAsync();

        Assert.Equal("m", d.Mensagem);
        Assert.Equal("1", d.Headers!["X-Exemplo"]);
        Assert.Null(d.Historico[0].StatusAnterior);
        Assert.Equal(Status.Aberto, d.Historico[0].StatusNovo);
        Assert.Equal(2, grupos[0].PorStatus["1"]);
        Assert.Equal("e", grupos[0].ExemploErroMensagem);
        Assert.Null(sistemas[0].UltimoContatoEm);
        Assert.Equal(
            [$"/v1/mensagens/{Id}", "/v1/falhas-agrupadas", "/v1/sistemas"],
            falso.Chamadas.Select(c => c.Url.AbsolutePath));
        Assert.Equal(["ate", "de"], Busca(falso.Chamadas[1].Url).Keys.Order());
    }

    private static string ResumoJson(string intervalo, string calculadoEm) => $$$"""
        {"intervalo":"{{{intervalo}}}","de":"2000-01-01T00:00:00Z","ate":"2000-01-02T00:00:00Z",
         "serie":[{"inicio":"2000-01-01T00:00:00Z","total":3},{"inicio":"2000-01-01T01:00:00Z","total":0}],
         "total":3,"total_anterior":5000000000,
         "por_sistema":[{"sistema":"sistema-exemplo","total":3}],
         "por_classe":[{"erro_classe":"sem classe","total":3}],
         "por_tipo":[{"tipo_origem":"job","total":3}],
         "abertas":{"calculado_em":{{{calculadoEm}}},"total":4,"sem_responsavel":1,
          "por_idade":[{"faixa":"1h","s1":1,"s2":0},{"faixa":"24h","s1":0,"s2":1},{"faixa":"7d","s1":1,"s2":0},{"faixa":"mais","s1":0,"s2":1}]}}
        """;

    [Fact]
    public async Task Resumo_le_todos_os_campos_e_aceita_calculado_em_nulo_ou_preenchido()
    {
        var (api, falso) = Cliente(
            (200, ResumoJson("minuto", "null")),
            (200, ResumoJson("hora", "\"2000-01-02T00:00:00Z\"")),
            (200, ResumoJson("dia", "null")));

        var r = await api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate });

        Assert.Equal("minuto", r.Intervalo);
        Assert.Equal(De, r.De);
        Assert.Equal(2, r.Serie.Count);
        Assert.Equal(0, r.Serie[1].Total);
        Assert.Equal(5_000_000_000L, r.TotalAnterior);
        Assert.Equal("sistema-exemplo", r.PorSistema[0].Sistema);
        Assert.Equal("sem classe", r.PorClasse[0].ErroClasse);
        Assert.Equal(TipoOrigem.Job, r.PorTipo[0].TipoOrigem);
        Assert.Null(r.Abertas.CalculadoEm);
        Assert.Equal(1, r.Abertas.SemResponsavel);
        Assert.Equal(["1h", "24h", "7d", "mais"], r.Abertas.PorIdade.Select(i => i.Faixa));
        Assert.Equal(1, r.Abertas.PorIdade[3].S2);
        Assert.Equal(1, r.Abertas.PorIdade[0].S1);

        Assert.Equal(new DateTimeOffset(2000, 1, 2, 0, 0, 0, TimeSpan.Zero), (await api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate })).Abertas.CalculadoEm);
        Assert.Equal("dia", (await api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate })).Intervalo);
        Assert.Equal(HttpMethod.Get, falso.Chamadas[0].Metodo);
        Assert.Equal("/v1/resumo", falso.Chamadas[0].Url.AbsolutePath);
        Assert.Equal($"Bearer {Chave}", falso.Chamadas[0].Autorizacao);
    }

    [Fact]
    public async Task Resumo_envia_sistema_e_tipo_origem_e_so_eles()
    {
        var (api, falso) = Cliente((200, ResumoJson("hora", "null")), (200, ResumoJson("hora", "null")));

        await api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate, Sistema = "sistema exemplo", TipoOrigem = TipoOrigem.Job });
        await api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate });

        var busca = Busca(falso.Chamadas[0].Url);
        Assert.Equal(["ate", "de", "sistema", "tipo_origem"], busca.Keys.Order());
        Assert.Equal("sistema exemplo", busca["sistema"]);
        Assert.Equal("job", busca["tipo_origem"]);
        Assert.Equal(De.ToString("O"), busca["de"]);
        Assert.DoesNotContain("status", falso.Chamadas[0].Url.Query);
        Assert.DoesNotContain("limite", falso.Chamadas[0].Url.Query);
        Assert.Equal(["ate", "de"], Busca(falso.Chamadas[1].Url).Keys.Order());
    }

    [Fact]
    public async Task Resumo_consulta_pesada_e_validacao_viram_ZeroDLQException_sem_repetir()
    {
        var (api, falso) = Cliente(
            (503, """{"erro":"consulta_pesada","mensagem":"Reduza o período."}"""),
            (400, """{"erro":"validacao","mensagem":"Campos inválidos.","campos":[{"campo":"limite","problema":"parâmetro desconhecido"}]}"""));

        var pesada = await Assert.ThrowsAsync<ZeroDLQException>(() => api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate }));
        Assert.Equal(503, pesada.Status);
        Assert.Equal("consulta_pesada", pesada.Erro);
        Assert.Equal("Reduza o período.", pesada.Message);
        Assert.Single(falso.Chamadas);

        var invalida = await Assert.ThrowsAsync<ZeroDLQException>(() => api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate }));
        Assert.Equal(400, invalida.Status);
        Assert.Equal("validacao", invalida.Erro);
        Assert.Equal("limite", invalida.Campos[0].Campo);
    }

    [Fact]
    public async Task Resumo_sem_serie_ou_abertas_esta_fora_do_contrato()
    {
        var (api, _) = Cliente((200, """{"intervalo":"hora"}"""));

        var erro = await Assert.ThrowsAsync<ZeroDLQException>(() => api.ResumoAsync(new FiltrosResumo { De = De, Ate = Ate }));
        Assert.Equal("interno", erro.Erro);
    }

    [Fact]
    public async Task Batimento_nao_envia_corpo_e_exige_204()
    {
        var (api, falso) = Cliente((204, null), (200, "<html>login</html>"));

        await api.BatimentoAsync();
        var erro = await Assert.ThrowsAsync<ZeroDLQException>(() => api.BatimentoAsync());

        Assert.Equal(200, erro.Status);
        Assert.Equal(HttpMethod.Post, falso.Chamadas[0].Metodo);
        Assert.Equal("/v1/batimento", falso.Chamadas[0].Url.AbsolutePath);
        Assert.Null(falso.Chamadas[0].Corpo);
        Assert.Null(falso.Chamadas[0].TipoConteudo);
    }

    [Fact]
    public async Task Erro_da_API_vira_ZeroDLQException_com_os_campos()
    {
        var (api, _) = Cliente((400, """{"erro":"validacao","mensagem":"Campos inválidos.","campos":[{"campo":"particao","problema":"obrigatório"}]}"""));

        var erro = await Assert.ThrowsAsync<ZeroDLQException>(() => api.IncluirFalhaAsync(Falha()));

        Assert.Equal(400, erro.Status);
        Assert.Equal("validacao", erro.Erro);
        Assert.Equal("Campos inválidos.", erro.Message);
        Assert.Equal(new CampoInvalido("particao", "obrigatório"), Assert.Single(erro.Campos));
        Assert.DoesNotContain(Chave, erro.ToString());
    }

    [Theory]
    [InlineData(502, "<html>bad gateway</html>")]
    [InlineData(500, "")]
    [InlineData(500, "[1]")]
    [InlineData(302, null)]
    [InlineData(200, "<html>login</html>")]
    [InlineData(200, "null")]
    [InlineData(200, "{}")]
    [InlineData(200, """{"sistemas":null}""")]
    public async Task Resposta_fora_do_contrato_vira_erro_interno(int status, string? corpo)
    {
        var (api, _) = Cliente((status, corpo));

        var erro = await Assert.ThrowsAsync<ZeroDLQException>(() => api.SistemasAsync());

        Assert.Equal(status, erro.Status);
        Assert.Equal("interno", erro.Erro);
        Assert.Empty(erro.Campos);
    }

    [Theory]
    [InlineData("https://api.exemplo.invalid", "https://api.exemplo.invalid/v1/sistemas")]
    [InlineData("https://api.exemplo.invalid/zerodlq/", "https://api.exemplo.invalid/zerodlq/v1/sistemas")]
    [InlineData("http://localhost:1234", "http://localhost:1234/v1/sistemas")]
    [InlineData("http://127.0.0.1:1234", "http://127.0.0.1:1234/v1/sistemas")]
    [InlineData("http://[::1]:1234", "http://[::1]:1234/v1/sistemas")]
    public async Task Url_aceita_https_e_http_so_local(string url, string esperada)
    {
        var falso = new Falso((200, """{"sistemas":[]}"""));

        await new ZeroDLQClient(url, Chave, falso).SistemasAsync();

        Assert.Equal(esperada, falso.Chamadas[0].Url.AbsoluteUri);
    }

    [Theory]
    [InlineData("")]
    [InlineData("api.exemplo.invalid")]
    [InlineData("/v1")]
    [InlineData("http://api.exemplo.invalid")]
    [InlineData("http://localhost.exemplo.invalid")]
    [InlineData("http://localhost@api.exemplo.invalid")]
    [InlineData("https://usuario:senha@api.exemplo.invalid")]
    [InlineData("https://api.exemplo.invalid/?a=1")]
    [InlineData("https://api.exemplo.invalid/#a")]
    [InlineData("ftp://localhost")]
    public void Url_invalida_falha_na_construcao(string url) =>
        Assert.Throws<ArgumentException>(() => new ZeroDLQClient(url, Chave));

    [Theory]
    [InlineData("")]
    [InlineData("zdlq_xxxxxxxx\n")]
    [InlineData("zdlq_xxxx xxxx")]
    [InlineData("zdlq_xxxxxxxxção")]
    public void Chave_invalida_falha_sem_aparecer_na_mensagem(string chave)
    {
        var erro = Assert.Throws<ArgumentException>(() => new ZeroDLQClient(Url, chave));

        Assert.DoesNotContain("zdlq_xxxx", erro.Message);
    }

    [Fact]
    public void Chave_nao_aparece_ao_imprimir_o_cliente()
    {
        using var api = new ZeroDLQClient(Url, Chave);

        Assert.DoesNotContain(Chave, api.ToString());
        Assert.DoesNotContain(Chave, JsonSerializer.Serialize(api, new JsonSerializerOptions { IncludeFields = true }));
    }

    [Fact]
    public void Handler_padrao_nao_segue_redirecionamento_nem_desliga_o_certificado()
    {
        using var https = ZeroDLQClient.CriarHandler(new Uri(Url));
        using var local = ZeroDLQClient.CriarHandler(new Uri("http://localhost"));

        Assert.False(https.AllowAutoRedirect);
        Assert.Null(https.SslOptions.RemoteCertificateValidationCallback);
        // http local não pode passar por proxy: a chave sairia da máquina em texto puro.
        Assert.False(local.UseProxy);
        Assert.True(https.UseProxy);
    }

    [Fact]
    public async Task Timeout_padrao_e_de_10_segundos_e_pode_ser_trocado()
    {
        using var padrao = new ZeroDLQClient(Url, Chave);
        Assert.Equal(TimeSpan.FromSeconds(10), padrao.Timeout);

        using var curto = new ZeroDLQClient(Url, Chave, new Pendurado(), TimeSpan.FromMilliseconds(50));
        var erro = await Assert.ThrowsAsync<TaskCanceledException>(() => curto.SistemasAsync());
        Assert.IsType<TimeoutException>(erro.InnerException);
    }

    private sealed class Pendurado : HttpMessageHandler
    {
        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage r, CancellationToken ct)
        {
            await Task.Delay(Timeout.Infinite, ct);
            throw new InvalidOperationException();
        }
    }
}
