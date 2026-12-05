// SPDX-License-Identifier: Apache-2.0
// Cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
// Uso apenas no servidor: a chave não pode ir no programa entregue ao usuário final.
unit ZeroDLQ;

interface

{$IF CompilerVersion < 34}
  {$MESSAGE FATAL 'ZeroDLQ: requer Delphi 10.4 ou superior'}
{$IFEND}

uses
  System.SysUtils, System.JSON;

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

  /// Resposta de erro da API. Rede, TLS e timeout saem como a exceção nativa da RTL.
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

  // Sem RTTI de campos: a chave não sai em serializadores como o REST.Json.
  {$RTTI EXPLICIT FIELDS([])}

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
    procedure ConsultarTodas(AFiltros: TJSONObject; const AAcao: TFunc<TJSONObject, Boolean>);
    function Detalhe(const AGuid: string): TJSONObject;
    function Agrupadas(AFiltros: TJSONObject): TJSONArray;
    procedure Batimento;
    function Sistemas: TJSONArray;
  end;

implementation

uses
  System.Classes, System.RegularExpressions, System.Net.URLClient, System.Net.HttpClient;

constructor EZeroDLQ.Create(AStatus: Integer; const AErro, AMensagem: string;
  const ACampos: TArray<TZeroDLQCampo>);
begin
  inherited Create(AMensagem);
  FStatus := AStatus;
  FErro := AErro;
  FCampos := ACampos;
end;

function Texto(AObjeto: TJSONObject; const ANome, APadrao: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.Values[ANome];
  // JSON null não é TJSONString e cai no padrão.
  if LValor is TJSONString then
    Result := LValor.Value
  else
    Result := APadrao;
end;

function ErroDaResposta(AStatus: Integer; AValor: TJSONValue): EZeroDLQ;
var
  LErro, LMensagem: string;
  LCampos: TArray<TZeroDLQCampo>;
  LLista: TJSONValue;
  I: Integer;
begin
  LErro := 'interno';
  LMensagem := Format('Resposta inesperada (HTTP %d)', [AStatus]);
  LCampos := nil;
  if (AValor is TJSONObject) and ((AStatus < 200) or (AStatus > 299)) then
  begin
    LErro := Texto(TJSONObject(AValor), 'erro', LErro);
    LMensagem := Texto(TJSONObject(AValor), 'mensagem', LMensagem);
    LLista := TJSONObject(AValor).Values['campos'];
    if LLista is TJSONArray then
    begin
      SetLength(LCampos, TJSONArray(LLista).Count);
      for I := 0 to High(LCampos) do
        if TJSONArray(LLista).Items[I] is TJSONObject then
        begin
          LCampos[I].Campo := Texto(TJSONObject(TJSONArray(LLista).Items[I]), 'campo', '');
          LCampos[I].Problema := Texto(TJSONObject(TJSONArray(LLista).Items[I]), 'problema', '');
        end;
    end;
  end;
  Result := EZeroDLQ.Create(AStatus, LErro, LMensagem, LCampos);
end;

function ListaDe(AObjeto: TJSONObject; const ANome: string): TJSONArray;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.Values[ANome];
  if not (LValor is TJSONArray) then
    raise EZeroDLQ.Create(200, 'interno', 'Resposta sem a lista ' + ANome, nil);
  Result := TJSONArray(LValor);
end;

// Codificação própria: um '+' de fuso horário não pode chegar como espaço.
function Codificar(const ATexto: string): string;
var
  LByte: Byte;
begin
  Result := '';
  for LByte in TEncoding.UTF8.GetBytes(ATexto) do
    if CharInSet(Char(LByte), ['A'..'Z', 'a'..'z', '0'..'9', '-', '.', '_', '~']) then
      Result := Result + Char(LByte)
    else
      Result := Result + '%' + IntToHex(LByte, 2);
end;

// status pode vir como lista; vazios e null ficam de fora.
function Consulta(AFiltros: TJSONObject): string;
var
  I, J: Integer;
  LValor: TJSONValue;
  LTexto: string;
begin
  Result := '';
  for I := 0 to AFiltros.Count - 1 do
  begin
    LValor := AFiltros.Pairs[I].JsonValue;
    LTexto := '';
    if LValor is TJSONArray then
    begin
      for J := 0 to TJSONArray(LValor).Count - 1 do
      begin
        if J > 0 then
          LTexto := LTexto + ',';
        LTexto := LTexto + TJSONArray(LValor).Items[J].Value;
      end;
    end
    else if not (LValor is TJSONNull) then
      LTexto := LValor.Value;
    if LTexto <> '' then
      Result := Result + '&' + Codificar(AFiltros.Pairs[I].JsonString.Value) + '=' + Codificar(LTexto);
  end;
  if Result <> '' then
    Result[1] := '?';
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

constructor TZeroDLQ.Create(const AUrl, AChave: string; ATimeoutMs: Integer);
const
  // Sem usuário@, barra invertida, query ou fragmento, que mudariam o servidor ou o caminho.
  URL_SEGURA = '^(?:https://[^\x00-\x20/\\?#@]+|http://(?:localhost|127\.0\.0\.1|\[::1\])(?::\d+)?)' +
    '(?:/[^\x00-\x20\\?#]*)?\z';
var
  LChar: Char;
  LChaveValida: Boolean;
begin
  inherited Create;
  if not TRegEx.IsMatch(AUrl, URL_SEGURA, [roIgnoreCase]) then
    raise EArgumentException.Create(
      'ZeroDLQ: a url precisa ser https:// (http:// só para localhost, 127.0.0.1 e [::1])');
  // Só ASCII visível. A chave nunca entra na mensagem de erro.
  LChaveValida := AChave.StartsWith('zdlq_') and (Length(AChave) > 5);
  for LChar in AChave do
    if (LChar <= ' ') or (LChar > '~') then
      LChaveValida := False;
  if not LChaveValida then
    raise EArgumentException.Create('ZeroDLQ: informe a chave zdlq_ do sistema');
  if ATimeoutMs < 1 then
    raise EArgumentException.Create('ZeroDLQ: ATimeoutMs deve ser maior que zero');
  FUrl := AUrl;
  while FUrl.EndsWith('/') do
    SetLength(FUrl, Length(FUrl) - 1);
  FChave := AChave;
  FTimeoutMs := ATimeoutMs;
end;

// ASemCorpo: 204 é sucesso e o resultado é nil.
function TZeroDLQ.Requisitar(const AMetodo, ACaminho: string; ACorpo: TJSONObject;
  ASemCorpo: Boolean): TJSONObject;
var
  LHttp: THTTPClient;
  LResposta: IHTTPResponse;
  LEnvio: TStream;
  LCabecalhos: TNetHeaders;
  LStatus: Integer;
  LTexto: string;
  LValor: TJSONValue;
begin
  LEnvio := nil;
  // Um THTTPClient por requisição: o TZeroDLQ pode ser usado por várias threads.
  // shortcut: sem reaproveitar conexão; guardar um cliente por thread se o volume pedir.
  LHttp := THTTPClient.Create;
  try
    // A chave vai no cabeçalho: não pode seguir para outro endereço.
    LHttp.HandleRedirects := False;
    LHttp.AllowCookies := False;
    LHttp.ConnectionTimeout := FTimeoutMs;
    LHttp.SendTimeout := FTimeoutMs;
    LHttp.ResponseTimeout := FTimeoutMs;

    LCabecalhos := [TNetHeader.Create('Authorization', 'Bearer ' + FChave),
      TNetHeader.Create('Accept', 'application/json')];
    if ACorpo <> nil then
    begin
      LEnvio := TBytesStream.Create(TEncoding.UTF8.GetBytes(ACorpo.ToJSON));
      LCabecalhos := LCabecalhos + [TNetHeader.Create('Content-Type', 'application/json')];
    end;

    if AMetodo = 'GET' then
      LResposta := LHttp.Get(FUrl + ACaminho, nil, LCabecalhos)
    else if AMetodo = 'PATCH' then
      LResposta := LHttp.Patch(FUrl + ACaminho, LEnvio, nil, LCabecalhos)
    else
      LResposta := LHttp.Post(FUrl + ACaminho, LEnvio, nil, LCabecalhos);

    LStatus := LResposta.StatusCode;
    try
      LTexto := LResposta.ContentAsString(TEncoding.UTF8);
    except
      on EEncodingError do
        LTexto := ''; // página de erro de proxy em outra codificação
    end;
  finally
    LResposta := nil;
    LHttp.Free;
    LEnvio.Free;
  end;

  if ASemCorpo and (LStatus = 204) then
    Exit(nil);
  LValor := TJSONObject.ParseJSONValue(LTexto);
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

procedure TZeroDLQ.ConsultarTodas(AFiltros: TJSONObject; const AAcao: TFunc<TJSONObject, Boolean>);
var
  LFiltros, LPagina: TJSONObject;
  LItens: TJSONArray;
  LCursor: string;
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
      LFiltros.RemovePair('cursor').Free;
      LFiltros.AddPair('cursor', LCursor);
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

end.
