using System.Globalization;
using System.Net.Http.Headers;
using System.Runtime.CompilerServices;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Text.Json.Serialization.Metadata;

namespace ZeroDLQ;

/// <summary>
/// Cliente da API v1 do ZeroDLQ, para uso no servidor. Seguro para uso concorrente:
/// crie um e reutilize. Nenhuma requisição é repetida automaticamente.
/// </summary>
public sealed class ZeroDLQClient : IDisposable
{
    private static readonly JsonSerializerOptions Json = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
        DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull,
        // O corpo não vai para HTML; sem isto cada aspa de um payload JSON vira " e pesa no limite de 1 MB.
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping,
        Converters = { new JsonStringEnumConverter<TipoOrigem>(JsonNamingPolicy.SnakeCaseLower, allowIntegerValues: false) },
        TypeInfoResolver = new DefaultJsonTypeInfoResolver { Modifiers = { RecusarNuloEmObrigatorio } },
    };

    // required só exige a presença do campo; "itens": null numa resposta passaria como sucesso (no .NET 8 não há opção pronta).
    private static void RecusarNuloEmObrigatorio(JsonTypeInfo tipo)
    {
        foreach (var propriedade in tipo.Properties)
            if (propriedade is { IsRequired: true, Set: { } definir })
                propriedade.Set = (objeto, valor) => definir(objeto, valor ?? throw new JsonException());
    }

    private readonly HttpClient _http;
    private readonly string _url;

    /// <param name="url">Endereço da instalação, por exemplo <c>https://zerodlq.exemplo.invalid</c>.</param>
    /// <param name="chave">Chave <c>zdlq_...</c> do sistema. Leia de variável de ambiente ou cofre.</param>
    /// <param name="timeout">Tempo máximo por requisição. Padrão: 10 segundos.</param>
    /// <exception cref="ArgumentException">URL ou chave inválida.</exception>
    public ZeroDLQClient(string url, string chave, TimeSpan? timeout = null)
        : this(url, chave, null, timeout)
    {
    }

    // handler substituto só para os testes: um handler de fora poderia seguir redirecionamento ou aceitar qualquer certificado.
    internal ZeroDLQClient(string url, string chave, HttpMessageHandler? handler, TimeSpan? timeout = null)
    {
        var endereco = ValidarUrl(url);
        // A mensagem de erro nunca repete o valor: ele é a chave.
        if (string.IsNullOrEmpty(chave) || chave.Any(c => c is < '!' or > '~'))
            throw new ArgumentException("ZeroDLQ: chave vazia ou com espaço, quebra de linha ou caractere fora do ASCII", nameof(chave));

        _url = endereco.AbsoluteUri.TrimEnd('/');
        _http = new HttpClient(handler ?? CriarHandler(endereco)) { Timeout = timeout ?? TimeSpan.FromSeconds(10) };
        _http.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", chave);
        _http.DefaultRequestHeaders.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
    }

    internal TimeSpan Timeout => _http.Timeout;

    internal static SocketsHttpHandler CriarHandler(Uri url) => new()
    {
        AllowAutoRedirect = false,
        UseCookies = false,
        // http só é aceito para a própria máquina; um proxy levaria a chave em texto puro para fora.
        UseProxy = url.Scheme == Uri.UriSchemeHttps,
        // Cliente de vida longa precisa renovar conexões para perceber mudança de DNS.
        PooledConnectionLifetime = TimeSpan.FromMinutes(5),
    };

    /// <summary>Registra uma falha. A API aceita duplicata: reenviar depois de um timeout pode criar dois registros.</summary>
    public Task<FalhaIncluida> IncluirFalhaAsync(NovaFalha falha, CancellationToken cancellationToken = default) =>
        EnviarAsync<FalhaIncluida>(HttpMethod.Post, "/v1/mensagens", falha, cancellationToken);

    public Task<StatusAlterado> AlterarStatusAsync(Guid guid, MudancaStatus mudanca, CancellationToken cancellationToken = default) =>
        EnviarAsync<StatusAlterado>(HttpMethod.Patch, $"/v1/mensagens/{guid:D}/status", mudanca, cancellationToken);

    /// <summary>Uma página. Para percorrer todas, use <see cref="ConsultarTodasAsync"/>.</summary>
    public Task<Pagina> ConsultarAsync(FiltrosConsulta filtros, CancellationToken cancellationToken = default) =>
        EnviarAsync<Pagina>(HttpMethod.Get, "/v1/mensagens?" + Query(filtros,
            ("origem", filtros.Origem),
            ("grupo", filtros.Grupo),
            ("erro_classe", filtros.ErroClasse),
            ("id_origem", filtros.IdOrigem),
            ("correlation_id", filtros.CorrelationId),
            ("assinatura", filtros.Assinatura),
            ("cursor", filtros.Cursor)), null, cancellationToken);

    /// <summary>Percorre o cursor até a última página.</summary>
    public async IAsyncEnumerable<Falha> ConsultarTodasAsync(FiltrosConsulta filtros, [EnumeratorCancellation] CancellationToken cancellationToken = default)
    {
        var cursor = filtros.Cursor;
        do
        {
            var pagina = await ConsultarAsync(filtros with { Cursor = cursor }, cancellationToken).ConfigureAwait(false);
            foreach (var falha in pagina.Itens) yield return falha;
            cursor = pagina.ProximoCursor;
        }
        while (!string.IsNullOrEmpty(cursor));
    }

    /// <summary>Payload, headers, stack trace e histórico.</summary>
    public Task<FalhaDetalhe> DetalheAsync(Guid guid, CancellationToken cancellationToken = default) =>
        EnviarAsync<FalhaDetalhe>(HttpMethod.Get, $"/v1/mensagens/{guid:D}", null, cancellationToken);

    /// <summary>Causas que mais se repetem no período.</summary>
    public async Task<IReadOnlyList<Grupo>> AgrupadasAsync(FiltrosComuns filtros, CancellationToken cancellationToken = default) =>
        (await EnviarAsync<Grupos>(HttpMethod.Get, "/v1/falhas-agrupadas?" + Query(filtros), null, cancellationToken).ConfigureAwait(false)).Lista;

    /// <summary>
    /// Totais e série de chegadas no período, mais a situação atual das falhas abertas. Um 503
    /// <c>consulta_pesada</c> (<see cref="ZeroDLQException"/>) pede período menor ou filtro de sistema; repetir não ajuda.
    /// </summary>
    public Task<Resumo> ResumoAsync(FiltrosResumo filtros, CancellationToken cancellationToken = default) =>
        EnviarAsync<Resumo>(HttpMethod.Get, "/v1/resumo?" + MontarQuery(
            ("de", filtros.De.ToString("O", CultureInfo.InvariantCulture)),
            ("ate", filtros.Ate.ToString("O", CultureInfo.InvariantCulture)),
            ("tipo_origem", filtros.TipoOrigem?.ToString().ToLowerInvariant()),
            ("sistema", filtros.Sistema)), null, cancellationToken);

    /// <summary>Avisa que o processo está vivo.</summary>
    public async Task BatimentoAsync(CancellationToken cancellationToken = default)
    {
        using var resposta = await _http.PostAsync(_url + "/v1/batimento", null, cancellationToken).ConfigureAwait(false);
        if (resposta.StatusCode != System.Net.HttpStatusCode.NoContent)
            throw await ErroAsync(resposta, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>Último contato de cada sistema que a chave enxerga.</summary>
    public async Task<IReadOnlyList<SistemaContato>> SistemasAsync(CancellationToken cancellationToken = default) =>
        (await EnviarAsync<Sistemas>(HttpMethod.Get, "/v1/sistemas", null, cancellationToken).ConfigureAwait(false)).Lista;

    public void Dispose() => _http.Dispose();

    private async Task<T> EnviarAsync<T>(HttpMethod metodo, string caminho, object? corpo, CancellationToken cancellationToken)
        where T : class
    {
        using var requisicao = new HttpRequestMessage(metodo, _url + caminho);
        if (corpo is not null)
        {
            requisicao.Content = new ByteArrayContent(JsonSerializer.SerializeToUtf8Bytes(corpo, corpo.GetType(), Json));
            requisicao.Content.Headers.ContentType = new MediaTypeHeaderValue("application/json");
        }

        using var resposta = await _http.SendAsync(requisicao, cancellationToken).ConfigureAwait(false);
        if (resposta.IsSuccessStatusCode &&
            await LerAsync<T>(resposta, cancellationToken).ConfigureAwait(false) is { } resultado)
            return resultado;
        throw await ErroAsync(resposta, cancellationToken).ConfigureAwait(false);
    }

    // null quando o corpo não é o JSON esperado (proxy, página de erro).
    private static async Task<T?> LerAsync<T>(HttpResponseMessage resposta, CancellationToken cancellationToken)
        where T : class
    {
        try
        {
            using var corpo = await resposta.Content.ReadAsStreamAsync(cancellationToken).ConfigureAwait(false);
            return await JsonSerializer.DeserializeAsync<T>(corpo, Json, cancellationToken).ConfigureAwait(false);
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static async Task<ZeroDLQException> ErroAsync(HttpResponseMessage resposta, CancellationToken cancellationToken)
    {
        var status = (int)resposta.StatusCode;
        var erro = resposta.IsSuccessStatusCode
            ? null
            : await LerAsync<CorpoErro>(resposta, cancellationToken).ConfigureAwait(false);
        return new ZeroDLQException(
            status,
            erro?.Erro ?? "interno",
            erro?.Mensagem ?? $"Resposta inesperada (HTTP {status})",
            erro?.Campos);
    }

    private static Uri ValidarUrl(string url)
    {
        // A mensagem não repete o valor: quem trocar a ordem dos argumentos passaria a chave aqui.
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri)
            || !(uri.Scheme == Uri.UriSchemeHttps
                 || (uri.Scheme == Uri.UriSchemeHttp && uri.Host is "localhost" or "127.0.0.1" or "[::1]"))
            || uri.UserInfo.Length > 0 || uri.Query.Length > 0 || uri.Fragment.Length > 0)
            throw new ArgumentException("ZeroDLQ: url deve ser https:// (http:// só para localhost, 127.0.0.1 e [::1]), sem usuário, query ou fragmento", nameof(url));
        return uri;
    }

    private static string Query(FiltrosComuns filtros, params (string Nome, string? Valor)[] outros)
    {
        (string Nome, string? Valor)[] comuns =
        [
            ("de", filtros.De.ToString("O", CultureInfo.InvariantCulture)),
            ("ate", filtros.Ate.ToString("O", CultureInfo.InvariantCulture)),
            ("status", filtros.Status is { } s ? string.Join(',', s.Select(v => ((int)v).ToString(CultureInfo.InvariantCulture))) : null),
            ("tipo_origem", filtros.TipoOrigem?.ToString().ToLowerInvariant()),
            ("sistema", filtros.Sistema),
            ("limite", filtros.Limite?.ToString(CultureInfo.InvariantCulture)),
        ];
        return MontarQuery(comuns.Concat(outros).ToArray());
    }

    private static string MontarQuery(params (string Nome, string? Valor)[] parametros) =>
        string.Join('&', parametros
            .Where(p => !string.IsNullOrEmpty(p.Valor))
            .Select(p => p.Nome + "=" + Uri.EscapeDataString(p.Valor!)));

    private sealed record CorpoErro(string? Erro, string? Mensagem, CampoInvalido[]? Campos);

    private sealed record Grupos
    {
        [JsonPropertyName("grupos")]
        public required IReadOnlyList<Grupo> Lista { get; init; }
    }

    private sealed record Sistemas
    {
        [JsonPropertyName("sistemas")]
        public required IReadOnlyList<SistemaContato> Lista { get; init; }
    }
}
