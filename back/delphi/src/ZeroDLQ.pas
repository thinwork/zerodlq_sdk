// SPDX-License-Identifier: Apache-2.0
// Cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
// Uso apenas no servidor: a chave não pode ir no programa entregue ao usuário final.
unit ZeroDLQ;

{$IFDEF FPC}
  {$MODE DELPHI}{$H+}
  {$MODESWITCH NESTEDPROCVARS}
  {$IFNDEF MSWINDOWS}
    {$MESSAGE FATAL 'ZeroDLQ: no Free Pascal, só Windows (o transporte é o WinHTTP)'}
  {$ENDIF}
{$ELSE}
  {$IF CompilerVersion < 34}
    {$MESSAGE FATAL 'ZeroDLQ: requer Delphi 10.4 ou superior'}
  {$IFEND}
{$ENDIF}

interface

uses
{$IFDEF FPC}
  SysUtils, fpjson;
{$ELSE}
  System.SysUtils, System.JSON;
{$ENDIF}

type
  TZeroDLQStatus = record
  const
    Aberto = 1;
    Reprocessado = 2;
    Fechado = 3;
    Cancelado = 4;
  end;

  TZeroDLQCampo = record
    Campo: string;
    Problema: string;
  end;

  /// Itens de TZeroDLQResumo, com os nomes do contrato na grafia do Pascal.
  /// As datas ficam como o texto ISO 8601 que a API devolve.
  TZeroDLQSerie = record
    Inicio: string;
    Total: Int64;
  end;

  TZeroDLQPorSistema = record
    Sistema: string;
    Total: Int64;
  end;

  TZeroDLQPorClasse = record
    ErroClasse: string;
    Total: Int64;
  end;

  TZeroDLQPorTipo = record
    TipoOrigem: string;
    Total: Int64;
  end;

  TZeroDLQPorIdade = record
    Faixa: string; // '1h', '24h', '7d' ou 'mais'
    S1: Int64;
    S2: Int64;
  end;

  TZeroDLQAbertas = record
    /// Vazio enquanto a API ainda não calculou (calculado_em nulo).
    CalculadoEm: string;
    Total: Int64;
    SemResponsavel: Int64;
    PorIdade: TArray<TZeroDLQPorIdade>;
  end;

  TZeroDLQResumo = record
    Intervalo: string; // 'minuto', 'hora' ou 'dia'
    De: string;
    Ate: string;
    Serie: TArray<TZeroDLQSerie>;
    Total: Int64;
    TotalAnterior: Int64;
    PorSistema: TArray<TZeroDLQPorSistema>;
    PorClasse: TArray<TZeroDLQPorClasse>;
    PorTipo: TArray<TZeroDLQPorTipo>;
    Abertas: TZeroDLQAbertas;
  end;

  /// Resposta de erro da API. Rede, TLS e timeout saem como outra exceção
  /// (no Free Pascal, EZeroDLQTransporte; no Delphi, a nativa da RTL).
  EZeroDLQ = class(Exception)
  private
    FStatus: Integer;
    FErro: string;
    FCampos: TArray<TZeroDLQCampo>;
  public
    constructor Create(AStatus: Integer; const AErro, AMensagem: string;
      const ACampos: TArray<TZeroDLQCampo>);
    property Status: Integer read FStatus;
    property Erro: string read FErro;
    property Campos: TArray<TZeroDLQCampo> read FCampos;
  end;

{$IFDEF FPC}
  EZeroDLQTransporte = class(Exception)
  private
    FCodigo: Cardinal;
  public
    constructor Create(ACodigo: Cardinal; const AEtapa: string);
    /// Código de erro do WinHTTP (12002 tempo esgotado, 12175 falha de TLS).
    property Codigo: Cardinal read FCodigo;
  end;

  /// Pode ser uma função aninhada.
  TZeroDLQAcao = function(AFalha: TJSONObject): Boolean is nested;
{$ELSE}
  TZeroDLQAcao = TFunc<TJSONObject, Boolean>;

  // Sem RTTI de campos: a chave não sai em serializadores como o REST.Json.
  {$RTTI EXPLICIT FIELDS([])}
{$ENDIF}

  /// Entradas e saídas são objetos JSON com os nomes do contrato.
  /// O que você passa continua seu; o que o método devolve é seu e deve ser liberado.
  TZeroDLQ = class
  strict private
    FUrl: string;
    FChave: string;
    FTimeoutMs: Integer;
    function Requisitar(const AMetodo, ACaminho: string; ACorpo: TJSONObject;
      ASemCorpo: Boolean = False): TJSONObject;
    function BuscarLista(const ACaminho, ANome: string): TJSONArray;
  public
    constructor Create(const AUrl, AChave: string; ATimeoutMs: Integer = 10000);
    /// Não é repetida automaticamente: a API aceita duplicata.
    function IncluirFalha(AFalha: TJSONObject): TJSONObject;
    function AlterarStatus(const AGuid: string; AMudanca: TJSONObject): TJSONObject;
    /// Uma página: itens e proximo_cursor.
    function Consultar(AFiltros: TJSONObject): TJSONObject;
    /// Percorre todas as páginas. O item só vale durante a chamada; devolva False para parar.
    procedure ConsultarTodas(AFiltros: TJSONObject; const AAcao: TZeroDLQAcao);
    function Detalhe(const AGuid: string): TJSONObject;
    function Agrupadas(AFiltros: TJSONObject): TJSONArray;
    procedure Batimento;
    function Sistemas: TJSONArray;
    /// Filtros: de e ate (obrigatórios), sistema e tipo_origem. Qualquer outro nome
    /// (status, limite, cursor...) levanta EArgumentException: a rota não os aceita.
    /// O resultado é um record, sem Free. Erro 503 consulta_pesada: EZeroDLQ com
    /// Erro = 'consulta_pesada'; reduza o período e repita (o SDK não repete).
    function Resumo(AFiltros: TJSONObject): TZeroDLQResumo;
  end;

implementation

uses
{$IFDEF FPC}
  Classes, Windows, winhttp, jsonparser;
{$ELSE}
  System.Classes, System.Net.URLClient, System.Net.HttpClient;
{$ENDIF}

type
{$IFDEF FPC}
  TTextoJson = TJSONStringType; // UTF-8
  TValorJson = TJSONData;
{$ELSE}
  TTextoJson = string;
  TValorJson = TJSONValue;
{$ENDIF}

constructor EZeroDLQ.Create(AStatus: Integer; const AErro, AMensagem: string;
  const ACampos: TArray<TZeroDLQCampo>);
begin
  inherited Create(AMensagem);
  FStatus := AStatus;
  FErro := AErro;
  FCampos := ACampos;
end;

// ---- diferenças entre System.JSON e fpjson ----

function Procurar(AObjeto: TJSONObject; const ANome: string): TValorJson;
begin
{$IFDEF FPC}
  Result := AObjeto.Find(ANome);
{$ELSE}
  Result := AObjeto.Values[ANome];
{$ENDIF}
end;

function ValorTexto(AValor: TValorJson): TTextoJson;
begin
{$IFDEF FPC}
  Result := AValor.AsString;
{$ELSE}
  Result := AValor.Value;
{$ENDIF}
end;

// Texto ou número (JSON null fica de fora).
function EhEscalar(AValor: TValorJson): Boolean;
begin
{$IFDEF FPC}
  Result := (AValor <> nil) and (AValor.JSONType in [jtString, jtNumber]);
{$ELSE}
  Result := AValor is TJSONString;
{$ENDIF}
end;

function EhNulo(AValor: TValorJson): Boolean;
begin
{$IFDEF FPC}
  Result := AValor.JSONType = jtNull;
{$ELSE}
  Result := AValor is TJSONNull;
{$ENDIF}
end;

// nil quando não é JSON.
function Interpretar(const ATexto: TTextoJson): TValorJson;
begin
{$IFDEF FPC}
  try
    Result := GetJSON(ATexto);
  except
    on Exception do
      Result := nil;
  end;
{$ELSE}
  Result := TJSONObject.ParseJSONValue(ATexto);
{$ENDIF}
end;

function Serializar(AValor: TValorJson): TTextoJson;
begin
{$IFDEF FPC}
  Result := AValor.AsJSON;
{$ELSE}
  Result := AValor.ToJSON;
{$ENDIF}
end;

function BytesUtf8(const ATexto: TTextoJson): TBytes;
begin
{$IFDEF FPC}
  Result := nil;
  SetLength(Result, Length(ATexto));
  if Result <> nil then
    Move(ATexto[1], Result[0], Length(Result));
{$ELSE}
  Result := TEncoding.UTF8.GetBytes(ATexto);
{$ENDIF}
end;

procedure DefinirCursor(AFiltros: TJSONObject; const ACursor: TTextoJson);
{$IFDEF FPC}
var
  I: Integer;
begin
  I := AFiltros.IndexOfName('cursor');
  if I >= 0 then
    AFiltros.Delete(I);
  AFiltros.Add('cursor', ACursor);
end;
{$ELSE}
begin
  AFiltros.RemovePair('cursor').Free;
  AFiltros.AddPair('cursor', ACursor);
end;
{$ENDIF}

// ---- comum ----

function Texto(AObjeto: TJSONObject; const ANome: string; const APadrao: TTextoJson): TTextoJson;
var
  LValor: TValorJson;
begin
  LValor := Procurar(AObjeto, ANome);
  if EhEscalar(LValor) then
    Result := ValorTexto(LValor)
  else
    Result := APadrao;
end;

function ErroDaResposta(AStatus: Integer; AValor: TValorJson): EZeroDLQ;
var
  LErro, LMensagem: TTextoJson;
  LCampos: TArray<TZeroDLQCampo>;
  LLista: TValorJson;
  LItem: TJSONObject;
  I: Integer;
begin
  LErro := 'interno';
  LMensagem := TTextoJson(Format('Resposta inesperada (HTTP %d)', [AStatus]));
  LCampos := nil;
  if (AValor is TJSONObject) and ((AStatus < 200) or (AStatus > 299)) then
  begin
    LErro := Texto(TJSONObject(AValor), 'erro', LErro);
    LMensagem := Texto(TJSONObject(AValor), 'mensagem', LMensagem);
    LLista := Procurar(TJSONObject(AValor), 'campos');
    if LLista is TJSONArray then
    begin
      SetLength(LCampos, TJSONArray(LLista).Count);
      for I := 0 to High(LCampos) do
        if TJSONArray(LLista).Items[I] is TJSONObject then
        begin
          LItem := TJSONObject(TJSONArray(LLista).Items[I]);
          LCampos[I].Campo := string(Texto(LItem, 'campo', ''));
          LCampos[I].Problema := string(Texto(LItem, 'problema', ''));
        end;
    end;
  end;
  Result := EZeroDLQ.Create(AStatus, string(LErro), string(LMensagem), LCampos);
end;

function ListaDe(AObjeto: TJSONObject; const ANome: string): TJSONArray;
var
  LValor: TValorJson;
begin
  LValor := Procurar(AObjeto, ANome);
  if not (LValor is TJSONArray) then
    raise EZeroDLQ.Create(200, 'interno', 'Resposta sem a lista ' + ANome, nil);
  Result := TJSONArray(LValor);
end;

function ObjetoDe(AObjeto: TJSONObject; const ANome: string): TJSONObject;
var
  LValor: TValorJson;
begin
  LValor := Procurar(AObjeto, ANome);
  if not (LValor is TJSONObject) then
    raise EZeroDLQ.Create(200, 'interno', 'Resposta sem o objeto ' + ANome, nil);
  Result := TJSONObject(LValor);
end;

function ItemDe(ALista: TJSONArray; AIndice: Integer): TJSONObject;
begin
  if not (ALista.Items[AIndice] is TJSONObject) then
    raise EZeroDLQ.Create(200, 'interno', 'Resposta com item inesperado em uma lista', nil);
  Result := TJSONObject(ALista.Items[AIndice]);
end;

function Inteiro(AObjeto: TJSONObject; const ANome: string): Int64;
begin
  Result := StrToInt64Def(string(Texto(AObjeto, ANome, '0')), 0);
end;

function LerResumo(AResposta: TJSONObject): TZeroDLQResumo;
var
  LLista: TJSONArray;
  LAbertas, LItem: TJSONObject;
  I: Integer;
begin
  Result.Intervalo := string(Texto(AResposta, 'intervalo', ''));
  Result.De := string(Texto(AResposta, 'de', ''));
  Result.Ate := string(Texto(AResposta, 'ate', ''));
  Result.Total := Inteiro(AResposta, 'total');
  Result.TotalAnterior := Inteiro(AResposta, 'total_anterior');

  LLista := ListaDe(AResposta, 'serie');
  SetLength(Result.Serie, LLista.Count);
  for I := 0 to LLista.Count - 1 do
  begin
    LItem := ItemDe(LLista, I);
    Result.Serie[I].Inicio := string(Texto(LItem, 'inicio', ''));
    Result.Serie[I].Total := Inteiro(LItem, 'total');
  end;

  LLista := ListaDe(AResposta, 'por_sistema');
  SetLength(Result.PorSistema, LLista.Count);
  for I := 0 to LLista.Count - 1 do
  begin
    LItem := ItemDe(LLista, I);
    Result.PorSistema[I].Sistema := string(Texto(LItem, 'sistema', ''));
    Result.PorSistema[I].Total := Inteiro(LItem, 'total');
  end;

  LLista := ListaDe(AResposta, 'por_classe');
  SetLength(Result.PorClasse, LLista.Count);
  for I := 0 to LLista.Count - 1 do
  begin
    LItem := ItemDe(LLista, I);
    Result.PorClasse[I].ErroClasse := string(Texto(LItem, 'erro_classe', ''));
    Result.PorClasse[I].Total := Inteiro(LItem, 'total');
  end;

  LLista := ListaDe(AResposta, 'por_tipo');
  SetLength(Result.PorTipo, LLista.Count);
  for I := 0 to LLista.Count - 1 do
  begin
    LItem := ItemDe(LLista, I);
    Result.PorTipo[I].TipoOrigem := string(Texto(LItem, 'tipo_origem', ''));
    Result.PorTipo[I].Total := Inteiro(LItem, 'total');
  end;

  LAbertas := ObjetoDe(AResposta, 'abertas');
  Result.Abertas.CalculadoEm := string(Texto(LAbertas, 'calculado_em', ''));
  Result.Abertas.Total := Inteiro(LAbertas, 'total');
  Result.Abertas.SemResponsavel := Inteiro(LAbertas, 'sem_responsavel');
  LLista := ListaDe(LAbertas, 'por_idade');
  SetLength(Result.Abertas.PorIdade, LLista.Count);
  for I := 0 to LLista.Count - 1 do
  begin
    LItem := ItemDe(LLista, I);
    Result.Abertas.PorIdade[I].Faixa := string(Texto(LItem, 'faixa', ''));
    Result.Abertas.PorIdade[I].S1 := Inteiro(LItem, 's1');
    Result.Abertas.PorIdade[I].S2 := Inteiro(LItem, 's2');
  end;
end;

// Codificação própria: um '+' de fuso horário não pode chegar como espaço.
function Codificar(const ATexto: TTextoJson): string;
var
  LBytes: TBytes;
  LByte: Byte;
begin
  Result := '';
  LBytes := BytesUtf8(ATexto);
  for LByte in LBytes do
    if CharInSet(Char(LByte), ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~']) then
      Result := Result + Char(LByte)
    else
      Result := Result + '%' + IntToHex(LByte, 2);
end;

// status pode vir como lista; vazios e null ficam de fora.
function Consulta(AFiltros: TJSONObject): string;
var
  I, J: Integer;
  LNome, LTexto: TTextoJson;
  LValor: TValorJson;
begin
  Result := '';
  for I := 0 to AFiltros.Count - 1 do
  begin
{$IFDEF FPC}
    LNome := AFiltros.Names[I];
    LValor := AFiltros.Items[I];
{$ELSE}
    LNome := AFiltros.Pairs[I].JsonString.Value;
    LValor := AFiltros.Pairs[I].JsonValue;
{$ENDIF}
    LTexto := '';
    if LValor is TJSONArray then
    begin
      for J := 0 to TJSONArray(LValor).Count - 1 do
      begin
        if J > 0 then
          LTexto := LTexto + ',';
        LTexto := LTexto + ValorTexto(TJSONArray(LValor).Items[J]);
      end;
    end
    else if not EhNulo(LValor) then
      LTexto := ValorTexto(LValor);
    if LTexto <> '' then
      Result := Result + '&' + Codificar(LNome) + '=' + Codificar(LTexto);
  end;
  if Result <> '' then
    Result[1] := '?';
end;

// A rota /v1/resumo não tem status, limite nem cursor: recusa antes de enviar.
procedure ConferirFiltrosDoResumo(AFiltros: TJSONObject);
var
  I: Integer;
  LNome: TTextoJson;
begin
  for I := 0 to AFiltros.Count - 1 do
  begin
{$IFDEF FPC}
    LNome := AFiltros.Names[I];
{$ELSE}
    LNome := AFiltros.Pairs[I].JsonString.Value;
{$ENDIF}
    if (LNome <> 'de') and (LNome <> 'ate') and (LNome <> 'sistema') and (LNome <> 'tipo_origem') then
      raise EArgumentException.Create('ZeroDLQ: Resumo aceita só de, ate, sistema e tipo_origem');
  end;
  if (Texto(AFiltros, 'de', '') = '') or (Texto(AFiltros, 'ate', '') = '') then
    raise EArgumentException.Create('ZeroDLQ: Resumo exige de e ate');
end;

// Impede que um valor vindo de fora mude o caminho da requisição.
function Segmento(const AGuid: string): string;
var
  LChar: Char;
begin
  if AGuid = '' then
    raise EArgumentException.Create('ZeroDLQ: guid inválido');
  for LChar in AGuid do
    if not CharInSet(LChar, ['0'..'9', 'a'..'f', 'A'..'F', '-']) then
      raise EArgumentException.Create('ZeroDLQ: guid inválido');
  Result := AGuid;
end;

// https em qualquer servidor; http só nos três locais. Sem usuário@, barra invertida,
// query ou fragmento, que mudariam o servidor ou o caminho.
function UrlSegura(const AUrl: string): Boolean;
const
  LOCAIS: array[0..2] of string = ('localhost', '127.0.0.1', '[::1]');
var
  LChar: Char;
  LServidor, LLocal, LPorta: string;
  LHttps: Boolean;
  I: Integer;
begin
  Result := False;
  for LChar in AUrl do
    if (LChar <= ' ') or CharInSet(LChar, ['\', '?', '#', #127]) then
      Exit;
  LHttps := SameText(Copy(AUrl, 1, 8), 'https://');
  if LHttps then
    LServidor := Copy(AUrl, 9, MaxInt)
  else if SameText(Copy(AUrl, 1, 7), 'http://') then
    LServidor := Copy(AUrl, 8, MaxInt)
  else
    Exit;
  I := Pos('/', LServidor);
  if I > 0 then
    SetLength(LServidor, I - 1);
  if (LServidor = '') or (Pos('@', LServidor) > 0) then
    Exit;
  if LHttps then
    Exit(True);
  for LLocal in LOCAIS do
    if SameText(Copy(LServidor, 1, Length(LLocal)), LLocal) then
    begin
      LPorta := Copy(LServidor, Length(LLocal) + 1, MaxInt);
      if LPorta = '' then
        Exit(True);
      if (LPorta[1] <> ':') or (Length(LPorta) = 1) then
        Exit;
      for I := 2 to Length(LPorta) do
        if not CharInSet(LPorta[I], ['0'..'9']) then
          Exit;
      Exit(True);
    end;
end;

// ---- transporte ----
// Garantias: não segue redirecionamento (a chave vai no cabeçalho), não configura
// TLS e não toca na validação do certificado.

{$IFDEF FPC}

// WinHTTP: valida o certificado por padrão, com o repositório do Windows, e não precisa
// de DLL do OpenSSL. O TFPHTTPClient do FPC 3.2.2 não valida o certificado.

// Não está declarada na unit winhttp do FPC 3.2.2.
function WinHttpSetTimeouts(hInternet: HINTERNET; nResolve, nConnect, nSend, nReceive: LongInt): LongBool;
  stdcall; external 'winhttp.dll';

constructor EZeroDLQTransporte.Create(ACodigo: Cardinal; const AEtapa: string);
begin
  inherited Create(Format('ZeroDLQ: falha de transporte ao %s (WinHTTP %d)', [AEtapa, ACodigo]));
  FCodigo := ACodigo;
end;

procedure Conferir(AOk: Boolean; const AEtapa: string);
begin
  if not AOk then
    raise EZeroDLQTransporte.Create(GetLastError, AEtapa);
end;

procedure Enviar(const AMetodo, AUrl, AChave: string; const ACorpo: TBytes; ATimeoutMs: Integer;
  out AStatus: Integer; out ATexto: TTextoJson);
var
  LUrl, LServidor, LMetodo, LCabecalhos: UnicodeString;
  LPartes: URL_COMPONENTS;
  LSessao, LConexao, LPedido: HINTERNET;
  LAcesso, LFlags, LOpcao, LCodigo, LTamanho, LLidos: DWORD;
  LBuffer: array[0..8191] of Byte;
  LDados: Pointer;
  LInicio: Integer;
begin
  AStatus := 0;
  ATexto := '';
  LUrl := UnicodeString(AUrl);
  LMetodo := UnicodeString(AMetodo);
  FillChar(LPartes, SizeOf(LPartes), 0);
  LPartes.dwStructSize := SizeOf(LPartes);
  LPartes.dwHostNameLength := DWORD(-1);
  LPartes.dwUrlPathLength := DWORD(-1);
  Conferir(WinHttpCrackUrl(PWideChar(LUrl), 0, 0, @LPartes), 'ler a url');
  SetString(LServidor, LPartes.lpszHostName, LPartes.dwHostNameLength);

  LFlags := 0;
  LAcesso := WINHTTP_ACCESS_TYPE_NO_PROXY; // http local: a chave não pode ir em claro a um proxy
  if LPartes.nScheme = INTERNET_SCHEME_HTTPS then
  begin
    LFlags := WINHTTP_FLAG_SECURE;
    LAcesso := WINHTTP_ACCESS_TYPE_DEFAULT_PROXY;
  end;

  LConexao := nil;
  LPedido := nil;
  LSessao := WinHttpOpen('zerodlq-pascal', LAcesso, nil, nil, 0);
  Conferir(LSessao <> nil, 'abrir o WinHTTP');
  try
    Conferir(WinHttpSetTimeouts(LSessao, ATimeoutMs, ATimeoutMs, ATimeoutMs, ATimeoutMs),
      'definir o tempo máximo');
    LConexao := WinHttpConnect(LSessao, PWideChar(LServidor), LPartes.nPort, 0);
    Conferir(LConexao <> nil, 'conectar');
    // lpszUrlPath aponta para dentro de LUrl e vai até o fim, com a query.
    LPedido := WinHttpOpenRequest(LConexao, PWideChar(LMetodo), LPartes.lpszUrlPath, nil, nil, nil, LFlags);
    Conferir(LPedido <> nil, 'criar a requisição');
    // Se não der para desligar, não envia.
    LOpcao := WINHTTP_DISABLE_REDIRECTS or WINHTTP_DISABLE_COOKIES or WINHTTP_DISABLE_AUTHENTICATION;
    Conferir(WinHttpSetOption(LPedido, WINHTTP_OPTION_DISABLE_FEATURE, @LOpcao, SizeOf(LOpcao)),
      'desligar o redirecionamento');

    LCabecalhos := 'Authorization: Bearer ' + UnicodeString(AChave) + #13#10 + 'Accept: application/json';
    LDados := nil;
    if Length(ACorpo) > 0 then
    begin
      LCabecalhos := LCabecalhos + #13#10 + 'Content-Type: application/json';
      LDados := @ACorpo[0];
    end;
    Conferir(WinHttpSendRequest(LPedido, PWideChar(LCabecalhos), DWORD(-1), LDados,
      Length(ACorpo), Length(ACorpo), 0), 'enviar');
    Conferir(WinHttpReceiveResponse(LPedido, nil), 'receber a resposta');

    LCodigo := 0;
    LTamanho := SizeOf(LCodigo);
    Conferir(WinHttpQueryHeaders(LPedido, WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER, nil,
      @LCodigo, @LTamanho, nil), 'ler o status');
    AStatus := LCodigo;

    repeat
      LLidos := 0;
      Conferir(WinHttpReadData(LPedido, @LBuffer[0], SizeOf(LBuffer), @LLidos), 'ler a resposta');
      if LLidos > 0 then
      begin
        LInicio := Length(ATexto);
        SetLength(ATexto, LInicio + Integer(LLidos));
        Move(LBuffer[0], ATexto[LInicio + 1], LLidos);
      end;
    until LLidos = 0;
  finally
    if LPedido <> nil then
      WinHttpCloseHandle(LPedido);
    if LConexao <> nil then
      WinHttpCloseHandle(LConexao);
    WinHttpCloseHandle(LSessao);
  end;
end;

{$ELSE}

procedure Enviar(const AMetodo, AUrl, AChave: string; const ACorpo: TBytes; ATimeoutMs: Integer;
  out AStatus: Integer; out ATexto: TTextoJson);
var
  LHttp: THTTPClient;
  LResposta: IHTTPResponse;
  LEnvio: TStream;
  LCabecalhos: TNetHeaders;
begin
  LEnvio := nil;
  // Um THTTPClient por requisição: o TZeroDLQ pode ser usado por várias threads.
  // shortcut: sem reaproveitar conexão; guardar um cliente por thread se o volume pedir.
  LHttp := THTTPClient.Create;
  try
    LHttp.HandleRedirects := False;
    LHttp.AllowCookies := False;
    LHttp.ConnectionTimeout := ATimeoutMs;
    LHttp.SendTimeout := ATimeoutMs;
    LHttp.ResponseTimeout := ATimeoutMs;

    LCabecalhos := [TNetHeader.Create('Authorization', 'Bearer ' + AChave),
      TNetHeader.Create('Accept', 'application/json')];
    if Length(ACorpo) > 0 then
    begin
      LEnvio := TBytesStream.Create(ACorpo);
      LCabecalhos := LCabecalhos + [TNetHeader.Create('Content-Type', 'application/json')];
    end;

    if AMetodo = 'GET' then
      LResposta := LHttp.Get(AUrl, nil, LCabecalhos)
    else if AMetodo = 'PATCH' then
      LResposta := LHttp.Patch(AUrl, LEnvio, nil, LCabecalhos)
    else
      LResposta := LHttp.Post(AUrl, LEnvio, nil, LCabecalhos);

    AStatus := LResposta.StatusCode;
    try
      ATexto := LResposta.ContentAsString(TEncoding.UTF8);
    except
      on EEncodingError do
        ATexto := ''; // página de erro de proxy em outra codificação
    end;
  finally
    LResposta := nil;
    LHttp.Free;
    LEnvio.Free;
  end;
end;

{$ENDIF}

// ---- cliente ----

constructor TZeroDLQ.Create(const AUrl, AChave: string; ATimeoutMs: Integer);
var
  LChar: Char;
  LChaveValida: Boolean;
begin
  inherited Create;
  if not UrlSegura(AUrl) then
    raise EArgumentException.Create(
      'ZeroDLQ: a url precisa ser https:// (http:// só para localhost, 127.0.0.1 e [::1])');
  // Só ASCII visível. A chave nunca entra na mensagem de erro.
  LChaveValida := (Copy(AChave, 1, 5) = 'zdlq_') and (Length(AChave) > 5);
  for LChar in AChave do
    if (LChar <= ' ') or (LChar > '~') then
      LChaveValida := False;
  if not LChaveValida then
    raise EArgumentException.Create('ZeroDLQ: informe a chave zdlq_ do sistema');
  if ATimeoutMs < 1 then
    raise EArgumentException.Create('ZeroDLQ: ATimeoutMs deve ser maior que zero');
  FUrl := AUrl;
  while (FUrl <> '') and (FUrl[Length(FUrl)] = '/') do
    SetLength(FUrl, Length(FUrl) - 1);
  FChave := AChave;
  FTimeoutMs := ATimeoutMs;
end;

// ASemCorpo: 204 é sucesso e o resultado é nil.
function TZeroDLQ.Requisitar(const AMetodo, ACaminho: string; ACorpo: TJSONObject;
  ASemCorpo: Boolean): TJSONObject;
var
  LCorpo: TBytes;
  LStatus: Integer;
  LTexto: TTextoJson;
  LValor: TValorJson;
begin
  LCorpo := nil;
  if ACorpo <> nil then
    LCorpo := BytesUtf8(Serializar(ACorpo));
  Enviar(AMetodo, FUrl + ACaminho, FChave, LCorpo, FTimeoutMs, LStatus, LTexto);

  if ASemCorpo and (LStatus = 204) then
    Exit(nil);
  LValor := Interpretar(LTexto);
  if (LStatus >= 200) and (LStatus <= 299) and (LValor is TJSONObject) then
    Exit(TJSONObject(LValor));
  try
    raise ErroDaResposta(LStatus, LValor);
  finally
    LValor.Free;
  end;
end;

function TZeroDLQ.BuscarLista(const ACaminho, ANome: string): TJSONArray;
var
  LResposta: TJSONObject;
begin
  LResposta := Requisitar('GET', ACaminho, nil);
  try
    Result := ListaDe(LResposta, ANome).Clone as TJSONArray;
  finally
    LResposta.Free;
  end;
end;

function TZeroDLQ.IncluirFalha(AFalha: TJSONObject): TJSONObject;
begin
  Result := Requisitar('POST', '/v1/mensagens', AFalha);
end;

function TZeroDLQ.AlterarStatus(const AGuid: string; AMudanca: TJSONObject): TJSONObject;
begin
  Result := Requisitar('PATCH', '/v1/mensagens/' + Segmento(AGuid) + '/status', AMudanca);
end;

function TZeroDLQ.Consultar(AFiltros: TJSONObject): TJSONObject;
begin
  Result := Requisitar('GET', '/v1/mensagens' + Consulta(AFiltros), nil);
end;

procedure TZeroDLQ.ConsultarTodas(AFiltros: TJSONObject; const AAcao: TZeroDLQAcao);
var
  LFiltros, LPagina: TJSONObject;
  LItens: TJSONArray;
  LCursor: TTextoJson;
  I: Integer;
begin
  LFiltros := AFiltros.Clone as TJSONObject;
  try
    repeat
      LPagina := Consultar(LFiltros);
      try
        LItens := ListaDe(LPagina, 'itens');
        for I := 0 to LItens.Count - 1 do
          if not AAcao(LItens.Items[I] as TJSONObject) then
            Exit;
        LCursor := Texto(LPagina, 'proximo_cursor', '');
      finally
        LPagina.Free;
      end;
      DefinirCursor(LFiltros, LCursor);
    until LCursor = '';
  finally
    LFiltros.Free;
  end;
end;

function TZeroDLQ.Detalhe(const AGuid: string): TJSONObject;
begin
  Result := Requisitar('GET', '/v1/mensagens/' + Segmento(AGuid), nil);
end;

function TZeroDLQ.Agrupadas(AFiltros: TJSONObject): TJSONArray;
begin
  Result := BuscarLista('/v1/falhas-agrupadas' + Consulta(AFiltros), 'grupos');
end;

procedure TZeroDLQ.Batimento;
begin
  Requisitar('POST', '/v1/batimento', nil, True).Free;
end;

function TZeroDLQ.Sistemas: TJSONArray;
begin
  Result := BuscarLista('/v1/sistemas', 'sistemas');
end;

function TZeroDLQ.Resumo(AFiltros: TJSONObject): TZeroDLQResumo;
var
  LResposta: TJSONObject;
begin
  ConferirFiltrosDoResumo(AFiltros);
  LResposta := Requisitar('GET', '/v1/resumo' + Consulta(AFiltros), nil);
  try
    Result := LerResumo(LResposta);
  finally
    LResposta.Free;
  end;
end;

end.
