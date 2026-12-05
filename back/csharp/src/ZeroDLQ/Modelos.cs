// Tipos do contrato (openapi.yaml). No JSON, cada propriedade vira o nome em snake_case.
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
    /// <c>muito_grande</c>, <c>tipo_nao_suportado</c>, <c>indisponivel</c> ou <c>interno</c>.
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
