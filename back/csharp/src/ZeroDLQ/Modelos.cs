// Tipos do contrato (openapi.yaml). No JSON, cada propriedade vira o nome em snake_case.
using System.Text.Json.Serialization;

namespace ZeroDLQ;

public enum Status
{
    Aberto = 1,
    Reprocessado = 2,
    Fechado = 3,
    Cancelado = 4,
}

public enum TipoOrigem
{
    Kafka,
    Mensageria,
    Api,
    Sql,
    Job,
}

/// <summary>
/// Por tipo, validado pela API: kafka exige <c>Grupo</c>, <c>Particao</c> e <c>OffsetOrigem</c>; os demais
/// não aceitam <c>Particao</c> nem <c>OffsetOrigem</c>; api, sql e job exigem <c>IdOrigem</c>.
/// </summary>
public sealed record NovaFalha
{
    public required TipoOrigem TipoOrigem { get; init; }
    public required string Origem { get; init; }
    public string? Grupo { get; init; }
    public int? Particao { get; init; }
    public long? OffsetOrigem { get; init; }
    public string? IdOrigem { get; init; }
    public string? Chave { get; init; }
    public required string Mensagem { get; init; }
    public bool? MensagemBase64 { get; init; }
    public IReadOnlyDictionary<string, string>? Headers { get; init; }
    public string? ErroClasse { get; init; }
    public required string ErroMensagem { get; init; }
    public string? StackTrace { get; init; }
    public int? Tentativas { get; init; }
    public DateTimeOffset? OcorridoEm { get; init; }
    public string? CorrelationId { get; init; }
    public string? Responsavel { get; init; }
}

public sealed record FalhaIncluida
{
    public required Guid Guid { get; init; }
    public required DateTimeOffset RegistradoEm { get; init; }
    public required Status Status { get; init; }
}

public sealed record MudancaStatus
{
    public required Status Status { get; init; }
    public required string Motivo { get; init; }
    public string? Usuario { get; init; }
}

public sealed record StatusAlterado
{
    public required Guid Guid { get; init; }
    public required Status StatusAnterior { get; init; }
    public required Status Status { get; init; }
    public required DateTimeOffset AlteradoEm { get; init; }
}

public record Falha
{
    public required Guid Guid { get; init; }
    public required DateTimeOffset RegistradoEm { get; init; }
    public required string Sistema { get; init; }
    public required TipoOrigem TipoOrigem { get; init; }
    public required string Origem { get; init; }
    public string? Grupo { get; init; }
    public int? Particao { get; init; }
    public long? OffsetOrigem { get; init; }
    public string? IdOrigem { get; init; }
    public string? ErroClasse { get; init; }
    public required string ErroMensagem { get; init; }
    public int? Tentativas { get; init; }
    public DateTimeOffset? OcorridoEm { get; init; }
    public string? CorrelationId { get; init; }
    public string? Responsavel { get; init; }
    public required string Assinatura { get; init; }
    public required Status Status { get; init; }
}

public sealed record Historico
{
    public Status? StatusAnterior { get; init; }
    public required Status StatusNovo { get; init; }
    public string? Motivo { get; init; }
    public string? AlteradoPorSistema { get; init; }
    public string? AlteradoPorUsuario { get; init; }
    public required DateTimeOffset AlteradoEm { get; init; }
}

public sealed record FalhaDetalhe : Falha
{
    public string? Chave { get; init; }
    public required string Mensagem { get; init; }
    public required bool MensagemBase64 { get; init; }
    public IReadOnlyDictionary<string, string>? Headers { get; init; }
    public string? StackTrace { get; init; }
    public required IReadOnlyList<Historico> Historico { get; init; }
}

public record FiltrosComuns
{
    /// <summary>Início do período, inclusivo.</summary>
    public required DateTimeOffset De { get; init; }
    /// <summary>Fim do período, exclusivo. Janela de até 31 dias.</summary>
    public required DateTimeOffset Ate { get; init; }
    public IReadOnlyList<Status>? Status { get; init; }
    public TipoOrigem? TipoOrigem { get; init; }
    /// <summary>Só vale para a chave do painel.</summary>
    public string? Sistema { get; init; }
    /// <summary>1 a 200, padrão 50.</summary>
    public int? Limite { get; init; }
}

public sealed record FiltrosConsulta : FiltrosComuns
{
    public string? Origem { get; init; }
    public string? Grupo { get; init; }
    public string? ErroClasse { get; init; }
    public string? IdOrigem { get; init; }
    public string? CorrelationId { get; init; }
    public string? Assinatura { get; init; }
    public string? Cursor { get; init; }
}

public sealed record Pagina
{
    public required IReadOnlyList<Falha> Itens { get; init; }
    public string? ProximoCursor { get; init; }
}

public sealed record Grupo
{
    public required string Assinatura { get; init; }
    public required string Sistema { get; init; }
    public string? Origem { get; init; }
    public string? ErroClasse { get; init; }
    public string? ExemploErroMensagem { get; init; }
    public required long Total { get; init; }
    /// <summary>Contagem por status; as chaves são "1" a "4".</summary>
    public required IReadOnlyDictionary<string, long> PorStatus { get; init; }
    public required DateTimeOffset PrimeiroRegistro { get; init; }
    public required DateTimeOffset UltimoRegistro { get; init; }
}

/// <summary>
/// Filtros de <see cref="ZeroDLQClient.ResumoAsync"/>. Esta rota não aceita <c>status</c> nem <c>limite</c>
/// (a API responde 400), por isso não há essas propriedades.
/// </summary>
public sealed record FiltrosResumo
{
    /// <summary>Início do período, inclusivo.</summary>
    public required DateTimeOffset De { get; init; }
    /// <summary>Fim do período, exclusivo.</summary>
    public required DateTimeOffset Ate { get; init; }
    public TipoOrigem? TipoOrigem { get; init; }
    /// <summary>Só vale para a chave do painel.</summary>
    public string? Sistema { get; init; }
}

/// <summary>Resposta de <see cref="ZeroDLQClient.ResumoAsync"/> (schema <c>Resumo</c> do contrato).</summary>
public sealed record Resumo
{
    /// <summary><c>minuto</c>, <c>hora</c> ou <c>dia</c>, conforme a janela pedida.</summary>
    public required string Intervalo { get; init; }
    /// <summary>Início efetivo da janela.</summary>
    public required DateTimeOffset De { get; init; }
    /// <summary>Fim efetivo da janela.</summary>
    public required DateTimeOffset Ate { get; init; }
    /// <summary>Completa: balde sem falha vem com <c>Total</c> 0.</summary>
    public required IReadOnlyList<BaldeResumo> Serie { get; init; }
    public required long Total { get; init; }
    /// <summary>Chegadas na janela de mesma duração imediatamente antes da efetiva.</summary>
    public required long TotalAnterior { get; init; }
    public required IReadOnlyList<ResumoPorSistema> PorSistema { get; init; }
    public required IReadOnlyList<ResumoPorClasse> PorClasse { get; init; }
    public required IReadOnlyList<ResumoPorTipo> PorTipo { get; init; }
    public required ResumoAbertas Abertas { get; init; }
}

public sealed record BaldeResumo
{
    /// <summary>Começo do balde.</summary>
    public required DateTimeOffset Inicio { get; init; }
    public required long Total { get; init; }
}

public sealed record ResumoPorSistema
{
    public required string Sistema { get; init; }
    public required long Total { get; init; }
}

public sealed record ResumoPorClasse
{
    public required string ErroClasse { get; init; }
    public required long Total { get; init; }
}

public sealed record ResumoPorTipo
{
    public required TipoOrigem TipoOrigem { get; init; }
    public required long Total { get; init; }
}

/// <summary>Situação atual das falhas em status 1 e 2; ignora <c>De</c> e <c>Ate</c>.</summary>
public sealed record ResumoAbertas
{
    /// <summary>Nulo até o primeiro cálculo.</summary>
    public DateTimeOffset? CalculadoEm { get; init; }
    public required long Total { get; init; }
    public required long SemResponsavel { get; init; }
    /// <summary>Sempre as quatro faixas: <c>1h</c>, <c>24h</c>, <c>7d</c> e <c>mais</c>.</summary>
    public required IReadOnlyList<ResumoIdade> PorIdade { get; init; }
}

public sealed record ResumoIdade
{
    public required string Faixa { get; init; }
    /// <summary>Contagem em status 1.</summary>
    [JsonPropertyName("s1")]
    public required long S1 { get; init; }
    /// <summary>Contagem em status 2.</summary>
    [JsonPropertyName("s2")]
    public required long S2 { get; init; }
}

/// <summary>Um sistema e o seu último contato.</summary>
public sealed record SistemaContato
{
    public required string Sistema { get; init; }
    public DateTimeOffset? UltimoContatoEm { get; init; }
}

public sealed record CampoInvalido(string Campo, string Problema);

/// <summary>Resposta de erro da API. Falha de rede e timeout saem como as exceções nativas do <see cref="HttpClient"/>.</summary>
public sealed class ZeroDLQException : Exception
{
    /// <summary>Código HTTP da resposta.</summary>
    public int Status { get; }

    /// <summary>
    /// <c>validacao</c>, <c>nao_autenticado</c>, <c>nao_encontrada</c>, <c>transicao_invalida</c>,
    /// <c>muito_grande</c>, <c>tipo_nao_suportado</c>, <c>indisponivel</c>, <c>consulta_pesada</c> ou <c>interno</c>.
    /// </summary>
    public string Erro { get; }

    public IReadOnlyList<CampoInvalido> Campos { get; }

    public ZeroDLQException(int status, string erro, string mensagem, IReadOnlyList<CampoInvalido>? campos = null)
        : base(mensagem)
    {
        Status = status;
        Erro = erro;
        Campos = campos ?? [];
    }
}
