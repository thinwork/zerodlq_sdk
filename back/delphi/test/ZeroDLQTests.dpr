// SPDX-License-Identifier: Apache-2.0
// Testes do cliente contra um servidor falso em 127.0.0.1 (Indy, que vem com o RAD Studio).
// Nada sai da máquina. Termina com ExitCode 1 se algo falhar.
program ZeroDLQTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.Classes, System.JSON, System.Generics.Collections, REST.Json,
  IdContext, IdCustomHTTPServer, IdHTTPServer, IdSocketHandle,
  ZeroDLQ in '..\src\ZeroDLQ.pas';

const
  PORTA = 18791;
  BASE = 'http://127.0.0.1:18791';
  CHAVE = 'zdlq_xxxxxxxx';
  GUID = '00000000-0000-0000-0000-000000000000';

type
  TChamada = record
    Linha, Autorizacao, TipoConteudo, Corpo: string;
  end;

  TResposta = record
    Status: Integer;
    Corpo, Destino: string;
    EsperaMs: Integer;
  end;

  TServidorFalso = class
  private
    FServidor: TIdHTTPServer;
    procedure Atender(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
      AResponseInfo: TIdHTTPResponseInfo);
    procedure AceitarAutorizacao(AContext: TIdContext; const AAuthType, AAuthData: string;
      var VUsername, VPassword: string; var VHandled: Boolean);
  public
    Chamadas: TList<TChamada>;
    Respostas: TList<TResposta>;
    constructor Create;
    destructor Destroy; override;
    procedure Programar(AStatus: Integer; const ACorpo: string = ''; const ADestino: string = '';
      AEsperaMs: Integer = 0);
    procedure Zerar;
  end;

var
  Servidor: TServidorFalso;
  Api: TZeroDLQ;
  Passaram, Falharam: Integer;

constructor TServidorFalso.Create;
var
  LPorta: TIdSocketHandle;
begin
  inherited Create;
  Chamadas := TList<TChamada>.Create;
  Respostas := TList<TResposta>.Create;
  FServidor := TIdHTTPServer.Create(nil);
  LPorta := FServidor.Bindings.Add;
  LPorta.IP := '127.0.0.1';
  LPorta.Port := PORTA;
  FServidor.OnCommandGet := Atender; // GET e POST
  FServidor.OnCommandOther := Atender; // PATCH
  FServidor.OnParseAuthentication := AceitarAutorizacao;
  FServidor.Active := True;
end;

destructor TServidorFalso.Destroy;
begin
  FServidor.Free;
  Chamadas.Free;
  Respostas.Free;
  inherited;
end;

// Sem isto o Indy recusa o esquema Bearer antes de chegar ao teste.
procedure TServidorFalso.AceitarAutorizacao(AContext: TIdContext; const AAuthType, AAuthData: string;
  var VUsername, VPassword: string; var VHandled: Boolean);
begin
  VHandled := True;
end;

procedure TServidorFalso.Atender(AContext: TIdContext; ARequestInfo: TIdHTTPRequestInfo;
  AResponseInfo: TIdHTTPResponseInfo);
var
  LChamada: TChamada;
  LResposta: TResposta;
  LBytes: TBytes;
begin
  LChamada.Linha := ARequestInfo.RawHTTPCommand;
  LChamada.Autorizacao := ARequestInfo.RawHeaders.Values['Authorization'];
  LChamada.TipoConteudo := ARequestInfo.ContentType;
  LChamada.Corpo := '';
  if (ARequestInfo.PostStream <> nil) and (ARequestInfo.PostStream.Size > 0) then
  begin
    SetLength(LBytes, ARequestInfo.PostStream.Size);
    ARequestInfo.PostStream.Position := 0;
    ARequestInfo.PostStream.ReadBuffer(LBytes[0], Length(LBytes));
    LChamada.Corpo := TEncoding.UTF8.GetString(LBytes);
  end;
  Chamadas.Add(LChamada);

  if Respostas.Count = 0 then
  begin
    AResponseInfo.ResponseNo := 599; // requisição que o teste não previu
    Exit;
  end;
  LResposta := Respostas[0];
  Respostas.Delete(0);
  if LResposta.EsperaMs > 0 then
    Sleep(LResposta.EsperaMs);
  AResponseInfo.ResponseNo := LResposta.Status;
  if LResposta.Destino <> '' then
    AResponseInfo.CustomHeaders.Values['Location'] := LResposta.Destino;
  AResponseInfo.ContentType := 'application/json';
  AResponseInfo.CharSet := 'utf-8';
  AResponseInfo.ContentText := LResposta.Corpo;
end;

procedure TServidorFalso.Programar(AStatus: Integer; const ACorpo, ADestino: string; AEsperaMs: Integer);
var
  LResposta: TResposta;
begin
  LResposta.Status := AStatus;
  LResposta.Corpo := ACorpo;
  LResposta.Destino := ADestino;
  LResposta.EsperaMs := AEsperaMs;
  Respostas.Add(LResposta);
end;

procedure TServidorFalso.Zerar;
begin
  Chamadas.Clear;
  Respostas.Clear;
end;

procedure Verificar(ACondicao: Boolean; const ADescricao: string);
begin
  if ACondicao then
    Inc(Passaram)
  else
  begin
    Inc(Falharam);
    Writeln('FALHOU: ', ADescricao);
  end;
end;

function Contem(const ATexto, ATrecho: string): Boolean;
begin
  Result := Pos(UpperCase(ATrecho), UpperCase(ATexto)) > 0;
end;

function Json(const ATexto: string): TJSONObject;
begin
  Result := TJSONObject.ParseJSONValue(ATexto) as TJSONObject;
  if Result = nil then
    raise Exception.Create('JSON do teste inválido: ' + ATexto);
end;

function Periodo: TJSONObject;
begin
  Result := Json('{"de":"2000-01-01T00:00:00+03:00","ate":"2000-01-02T00:00:00Z"}');
end;

procedure Recusa(const AUrl, AChave: string; const ADescricao: string);
begin
  try
    TZeroDLQ.Create(AUrl, AChave).Free;
    Verificar(False, 'deveria recusar: ' + ADescricao);
  except
    on E: EArgumentException do
      Verificar(not Contem(E.Message, 'xxxxxxxx'), 'chave na mensagem de erro: ' + ADescricao);
  end;
end;

procedure EsperaErro(const AAcao: TProc; AStatus: Integer; const AErro, ADescricao: string);
begin
  try
    AAcao();
    Verificar(False, 'deveria dar erro: ' + ADescricao);
  except
    on E: EZeroDLQ do
      Verificar((E.Status = AStatus) and (E.Erro = AErro),
        Format('%s: veio %d %s', [ADescricao, E.Status, E.Erro]));
  end;
end;

procedure TestarConstrucao;
const
  URLS_RUINS: array[0..8] of string = ('', 'api.exemplo.invalid', 'http://api.exemplo.invalid',
    'ftp://api.exemplo.invalid', 'https://usuario@api.exemplo.invalid', 'https://api.exemplo.invalid?a=1',
    'https://api.exemplo.invalid\x', 'https://api exemplo.invalid', 'http://localhost.exemplo.invalid');
  URLS_BOAS: array[0..4] of string = ('https://api.exemplo.invalid/', 'HTTPS://api.exemplo.invalid:8443/base',
    'http://localhost:1', 'http://127.0.0.1', 'http://[::1]:8080/base');
var
  LUrl: string;
begin
  for LUrl in URLS_RUINS do
    Recusa(LUrl, CHAVE, 'url ' + LUrl);
  for LUrl in URLS_BOAS do
    try
      TZeroDLQ.Create(LUrl, CHAVE).Free;
      Verificar(True, '');
    except
      on E: Exception do
        Verificar(False, 'deveria aceitar ' + LUrl);
    end;

  Recusa(BASE, '', 'chave vazia');
  Recusa(BASE, 'zdlq_', 'só o prefixo');
  Recusa(BASE, 'xxxxxxxx', 'sem prefixo');
  Recusa(BASE, 'zdlq_ xxxxxxxx', 'espaço');
  Recusa(BASE, 'zdlq_xxxxxxxx' + #13#10, 'quebra de linha');
  Recusa(BASE, 'zdlq_xxxxxxxx' + #9, 'tabulação');
  Recusa(BASE, 'zdlq_xxxxxxxx' + #0, 'nulo');
  Recusa(BASE, 'zdlq_xxxxxxxx' + #127, 'DEL');
  Recusa(BASE, 'zdlq_xxxxxxxx' + Char($E7), 'não ASCII');

  Verificar(not Contem(TJson.ObjectToJsonString(Api), 'xxxxxxxx'), 'chave na serialização do cliente');
  Verificar(not Contem(Api.ToString, 'xxxxxxxx'), 'chave no ToString');
end;

procedure TestarInclusaoEStatus;
var
  LFalha, LEnviado, LResposta: TJSONObject;
  LTexto: string;
begin
  // c cedilha, aspas, quebra de linha, tabulação, controle e euro
  LTexto := Char($E7) + ' "a"' + #10#9#1 + Char($20AC);
  Servidor.Zerar;
  Servidor.Programar(201, '{"guid":"' + GUID + '","status":1}');
  LFalha := TJSONObject.Create;
  try
    LFalha.AddPair('tipo_origem', 'job').AddPair('mensagem', LTexto);
    LResposta := Api.IncluirFalha(LFalha);
    try
      Verificar(LResposta.Values['guid'].Value = GUID, 'guid da resposta');
    finally
      LResposta.Free;
    end;
  finally
    LFalha.Free;
  end;
  Verificar(Contem(Servidor.Chamadas[0].Linha, 'POST /v1/mensagens HTTP'), 'caminho da inclusão');
  Verificar(Servidor.Chamadas[0].Autorizacao = 'Bearer ' + CHAVE, 'cabeçalho Authorization');
  Verificar(Servidor.Chamadas.Count = 1, 'uma inclusão, uma requisição');
  Verificar(Contem(Servidor.Chamadas[0].TipoConteudo, 'application/json'), 'Content-Type');
  LEnviado := Json(Servidor.Chamadas[0].Corpo);
  try
    Verificar(LEnviado.Values['mensagem'].Value = LTexto, 'corpo UTF-8 chega íntegro');
  finally
    LEnviado.Free;
  end;

  Servidor.Zerar;
  Servidor.Programar(200, '{}');
  LFalha := Json('{"status":3,"motivo":"exemplo"}');
  try
    Api.AlterarStatus(GUID, LFalha).Free;
  finally
    LFalha.Free;
  end;
  Verificar(Contem(Servidor.Chamadas[0].Linha, 'PATCH /v1/mensagens/' + GUID + '/status HTTP'), 'PATCH');
  Verificar(Contem(Servidor.Chamadas[0].Corpo, '"motivo"'), 'corpo do PATCH');
end;

procedure TestarGuid;
const
  RUINS: array[0..3] of string = ('', '..', 'a/b', 'a?x=1');
var
  LGuid: string;
begin
  Servidor.Zerar;
  for LGuid in RUINS do
  begin
    try
      Api.Detalhe(LGuid).Free;
      Verificar(False, 'detalhe aceitou guid ' + LGuid);
    except
      on E: EArgumentException do
        Verificar(True, '');
    end;
    try
      Api.AlterarStatus(LGuid, nil).Free;
      Verificar(False, 'alterarStatus aceitou guid ' + LGuid);
    except
      on E: EArgumentException do
        Verificar(True, '');
    end;
  end;
  Verificar(Servidor.Chamadas.Count = 0, 'guid inválido não chega ao servidor');
end;

procedure TestarConsultas;
var
  LFiltros: TJSONObject;
  LLista: TJSONArray;
  LLinha, LVistos: string;
begin
  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[],"proximo_cursor":null}');
  LFiltros := Json('{"de":"2000-01-01T00:00:00+03:00","status":[1,2],"limite":10,"origem":null,"grupo":""}');
  try
    LFiltros.AddPair('correlation_id', 'a&b c+' + Char($E7));
    Api.Consultar(LFiltros).Free;
  finally
    LFiltros.Free;
  end;
  LLinha := Servidor.Chamadas[0].Linha;
  Verificar(Contem(LLinha, '%2B03'), '+ do fuso codificado: ' + LLinha);
  Verificar(Contem(LLinha, 'correlation_id=a%26b%20c%2B%C3%A7'), 'caracteres especiais: ' + LLinha);
  Verificar(Contem(LLinha, 'status=1%2C2') or Contem(LLinha, 'status=1,2'), 'lista de status: ' + LLinha);
  Verificar(Contem(LLinha, 'limite=10'), 'limite');
  Verificar(not Contem(LLinha, 'origem=') and not Contem(LLinha, 'grupo='), 'vazios omitidos');
  Verificar(Servidor.Chamadas[0].Corpo = '', 'GET sem corpo');

  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[{"guid":"a"}],"proximo_cursor":"c2"}');
  Servidor.Programar(200, '{"itens":[{"guid":"b"}],"proximo_cursor":null}');
  LVistos := '';
  LFiltros := Periodo;
  try
    Api.ConsultarTodas(LFiltros,
      function(AFalha: TJSONObject): Boolean
      begin
        LVistos := LVistos + AFalha.Values['guid'].Value;
        Result := True;
      end);
    Verificar(LFiltros.Values['cursor'] = nil, 'filtros de quem chamou não mudam');
  finally
    LFiltros.Free;
  end;
  Verificar(LVistos = 'ab', 'todas as páginas: ' + LVistos);
  Verificar(Servidor.Chamadas.Count = 2, 'duas requisições');
  Verificar(Contem(Servidor.Chamadas[1].Linha, 'cursor=c2') and Contem(Servidor.Chamadas[1].Linha, 'de=2000'),
    'cursor e filtros na segunda página');

  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[{"guid":"a"},{"guid":"b"}],"proximo_cursor":"c2"}');
  LFiltros := Periodo;
  try
    Api.ConsultarTodas(LFiltros,
      function(AFalha: TJSONObject): Boolean
      begin
        Result := False;
      end);
  finally
    LFiltros.Free;
  end;
  Verificar(Servidor.Chamadas.Count = 1, 'False interrompe');

  Servidor.Zerar;
  Servidor.Programar(200, '{"guid":"' + GUID + '"}');
  Servidor.Programar(200, '{"grupos":[]}');
  Servidor.Programar(200, '{"sistemas":[{"sistema":"exemplo","ultimo_contato_em":null}]}');
  Api.Detalhe(GUID).Free;
  LFiltros := Periodo;
  try
    LLista := Api.Agrupadas(LFiltros);
    try
      Verificar(LLista.Count = 0, 'grupos');
    finally
      LLista.Free;
    end;
  finally
    LFiltros.Free;
  end;
  LLista := Api.Sistemas;
  try
    Verificar(LLista.Count = 1, 'sistemas');
  finally
    LLista.Free;
  end;
  Verificar(Contem(Servidor.Chamadas[0].Linha, 'GET /v1/mensagens/' + GUID + ' HTTP'), 'caminho do detalhe');
  Verificar(Contem(Servidor.Chamadas[1].Linha, 'GET /v1/falhas-agrupadas?'), 'caminho de agrupadas');
  Verificar(Contem(Servidor.Chamadas[2].Linha, 'GET /v1/sistemas HTTP'), 'caminho de sistemas');

  Servidor.Zerar;
  Servidor.Programar(204);
  Api.Batimento;
  Verificar(Contem(Servidor.Chamadas[0].Linha, 'POST /v1/batimento HTTP'), 'batimento');
  Verificar(Servidor.Chamadas[0].Corpo = '', 'batimento sem corpo');
  Verificar(Servidor.Chamadas[0].TipoConteudo = '', 'batimento sem Content-Type');
end;

procedure ChamarSistemas;
begin
  Api.Sistemas.Free;
end;

procedure TestarResumo;
var
  LFiltros: TJSONObject;
  LResumo: TZeroDLQResumo;
  LAlvo: string;

  procedure RecusaFiltros(const AJson, ADescricao: string);
  var
    LRecusa: TJSONObject;
  begin
    LRecusa := Json(AJson);
    try
      try
        Api.Resumo(LRecusa);
        Verificar(False, 'deveria recusar: ' + ADescricao);
      except
        on EArgumentException do
          Verificar(True, ADescricao);
      end;
    finally
      LRecusa.Free;
    end;
  end;

begin
  Servidor.Zerar;
  Servidor.Programar(200, '{"intervalo":"hora","de":"2000-01-01T00:00:00Z","ate":"2000-01-01T02:00:00Z","serie":[{"inicio":"2000-01-01T00:00:00Z","total":3},{"inicio":"2000-01-01T01:00:00Z","total":0}],"total":3,"total_anterior":5,"por_sistema":[{"sistema":"sistema-exemplo","total":3}],"por_classe":[{"erro_classe":"sem classe","total":2},{"erro_classe":"ErroDeValidacao","total":1}],"por_tipo":[{"tipo_origem":"kafka","total":3}],"abertas":{"calculado_em":null,"total":4,"sem_responsavel":1,"por_idade":[{"faixa":"1h","s1":1,"s2":0},{"faixa":"24h","s1":2,"s2":0},{"faixa":"7d","s1":0,"s2":1},{"faixa":"mais","s1":0,"s2":0}]}}');
  LFiltros := Json('{"de":"2000-01-01T00:00:00+03:00","ate":"2000-01-01T02:00:00Z","sistema":"sistema-exemplo","tipo_origem":"kafka"}');
  try
    LResumo := Api.Resumo(LFiltros);
  finally
    LFiltros.Free;
  end;
  LAlvo := Servidor.Chamadas[0].Linha;
  Verificar(Contem(LAlvo, '/v1/resumo?de='), 'caminho do resumo: ' + LAlvo);
  Verificar(Contem(LAlvo, '%2B03'), '+ do fuso codificado: ' + LAlvo);
  Verificar(Contem(LAlvo, 'sistema=sistema-exemplo') and Contem(LAlvo, 'tipo_origem=kafka'), 'filtros opcionais: ' + LAlvo);
  Verificar(not Contem(LAlvo, 'status') and not Contem(LAlvo, 'limite') and not Contem(LAlvo, 'cursor'), 'sem status, limite nem cursor');
  Verificar(Contem(LAlvo, 'GET '), 'GET');
  Verificar(Servidor.Chamadas[0].Corpo = '', 'GET sem corpo');
  Verificar(LResumo.Intervalo = 'hora', 'intervalo') ;
  Verificar((LResumo.De = '2000-01-01T00:00:00Z') and (LResumo.Ate = '2000-01-01T02:00:00Z'), 'janela efetiva');
  Verificar((LResumo.Total = 3) and (LResumo.TotalAnterior = 5), 'totais');
  Verificar((Length(LResumo.Serie) = 2) and (LResumo.Serie[0].Inicio = '2000-01-01T00:00:00Z') and (LResumo.Serie[0].Total = 3) and (LResumo.Serie[1].Total = 0), 'série');
  Verificar((Length(LResumo.PorSistema) = 1) and (LResumo.PorSistema[0].Sistema = 'sistema-exemplo') and (LResumo.PorSistema[0].Total = 3), 'por sistema');
  Verificar((Length(LResumo.PorClasse) = 2) and (LResumo.PorClasse[0].ErroClasse = 'sem classe') and (LResumo.PorClasse[1].Total = 1), 'por classe');
  Verificar((Length(LResumo.PorTipo) = 1) and (LResumo.PorTipo[0].TipoOrigem = 'kafka') and (LResumo.PorTipo[0].Total = 3), 'por tipo');
  Verificar(LResumo.Abertas.CalculadoEm = '', 'calculado_em nulo');
  Verificar((LResumo.Abertas.Total = 4) and (LResumo.Abertas.SemResponsavel = 1), 'abertas');
  Verificar((Length(LResumo.Abertas.PorIdade) = 4) and (LResumo.Abertas.PorIdade[0].Faixa = '1h') and (LResumo.Abertas.PorIdade[1].S1 = 2) and (LResumo.Abertas.PorIdade[2].S2 = 1) and (LResumo.Abertas.PorIdade[3].Faixa = 'mais'), 'por idade');

  Servidor.Zerar;
  Servidor.Programar(200, '{"intervalo":"dia","de":"2000-01-01T00:00:00Z","ate":"2000-01-01T02:00:00Z","serie":[{"inicio":"2000-01-01T00:00:00Z","total":3},{"inicio":"2000-01-01T01:00:00Z","total":0}],"total":3,"total_anterior":5,"por_sistema":[{"sistema":"sistema-exemplo","total":3}],"por_classe":[{"erro_classe":"sem classe","total":2},{"erro_classe":"ErroDeValidacao","total":1}],"por_tipo":[{"tipo_origem":"kafka","total":3}],"abertas":{"calculado_em":"2000-01-02T00:00:00Z","total":4,"sem_responsavel":1,"por_idade":[{"faixa":"1h","s1":1,"s2":0},{"faixa":"24h","s1":2,"s2":0},{"faixa":"7d","s1":0,"s2":1},{"faixa":"mais","s1":0,"s2":0}]}}');
  Servidor.Programar(200, '{"intervalo":"minuto","de":"2000-01-01T00:00:00Z","ate":"2000-01-01T02:00:00Z","serie":[{"inicio":"2000-01-01T00:00:00Z","total":3},{"inicio":"2000-01-01T01:00:00Z","total":0}],"total":3,"total_anterior":5,"por_sistema":[{"sistema":"sistema-exemplo","total":3}],"por_classe":[{"erro_classe":"sem classe","total":2},{"erro_classe":"ErroDeValidacao","total":1}],"por_tipo":[{"tipo_origem":"kafka","total":3}],"abertas":{"calculado_em":null,"total":4,"sem_responsavel":1,"por_idade":[{"faixa":"1h","s1":1,"s2":0},{"faixa":"24h","s1":2,"s2":0},{"faixa":"7d","s1":0,"s2":1},{"faixa":"mais","s1":0,"s2":0}]}}');
  LFiltros := Periodo;
  try
    LResumo := Api.Resumo(LFiltros);
    Verificar((LResumo.Intervalo = 'dia') and (LResumo.Abertas.CalculadoEm = '2000-01-02T00:00:00Z'), 'intervalo dia, calculado_em preenchido');
    LResumo := Api.Resumo(LFiltros);
    Verificar(LResumo.Intervalo = 'minuto', 'intervalo minuto');
  finally
    LFiltros.Free;
  end;
  LAlvo := Servidor.Chamadas[0].Linha;
  Verificar(not Contem(LAlvo, 'sistema=') and not Contem(LAlvo, 'tipo_origem='), 'sem filtros opcionais');

  // 503 consulta_pesada: erro da API, uma só requisição (sem repetição).
  Servidor.Zerar;
  Servidor.Programar(503, '{"erro":"consulta_pesada","mensagem":"Período grande demais: reduza a janela."}');
  LFiltros := Periodo;
  try
    try
      Api.Resumo(LFiltros);
      Verificar(False, 'consulta_pesada deveria dar erro');
    except
      on E: EZeroDLQ do
        Verificar((E.Status = 503) and (E.Erro = 'consulta_pesada') and Contem(E.Message, 'reduza a janela'),
          Format('consulta_pesada: veio %d %s', [E.Status, E.Erro]));
    end;
  finally
    LFiltros.Free;
  end;
  Verificar(Servidor.Chamadas.Count = 1, 'consulta_pesada não é repetida');

  // 400 da API.
  Servidor.Zerar;
  Servidor.Programar(400, '{"erro":"validacao","mensagem":"Parâmetros inválidos","campos":[{"campo":"de","problema":"obrigatório"}]}');
  LFiltros := Periodo;
  try
    try
      Api.Resumo(LFiltros);
      Verificar(False, '400 deveria dar erro');
    except
      on E: EZeroDLQ do
        Verificar((E.Status = 400) and (E.Erro = 'validacao') and (Length(E.Campos) = 1) and (E.Campos[0].Campo = 'de'),
          Format('400: veio %d %s', [E.Status, E.Erro]));
    end;
  finally
    LFiltros.Free;
  end;

  // Filtros que a rota não tem: recusados antes de enviar.
  Servidor.Zerar;
  RecusaFiltros('{"de":"2000-01-01T00:00:00Z","ate":"2000-01-02T00:00:00Z","limite":10}', 'limite recusado');
  RecusaFiltros('{"de":"2000-01-01T00:00:00Z","ate":"2000-01-02T00:00:00Z","status":[1]}', 'status recusado');
  RecusaFiltros('{"de":"2000-01-01T00:00:00Z","ate":"2000-01-02T00:00:00Z","cursor":"c"}', 'cursor recusado');
  RecusaFiltros('{"ate":"2000-01-02T00:00:00Z"}', 'de obrigatório');
  RecusaFiltros('{"de":"2000-01-01T00:00:00Z","ate":""}', 'ate obrigatório');
  Verificar(Servidor.Chamadas.Count = 0, 'filtro inválido não chega ao servidor');
end;

procedure TestarErros;
var
  LRapido: TZeroDLQ;
begin
  Servidor.Zerar;
  Servidor.Programar(400, '{"erro":"validacao","mensagem":"Campos invalidos.",' +
    '"campos":[{"campo":"particao","problema":"obrigatorio"}]}');
  try
    ChamarSistemas;
    Verificar(False, 'deveria dar erro de validação');
  except
    on E: EZeroDLQ do
      Verificar((E.Status = 400) and (E.Erro = 'validacao') and (E.Message = 'Campos invalidos.') and
        (Length(E.Campos) = 1) and (E.Campos[0].Campo = 'particao') and
        (E.Campos[0].Problema = 'obrigatorio'), 'campos do erro');
  end;

  Servidor.Zerar;
  Servidor.Programar(502, '<html>bad gateway</html>');
  Servidor.Programar(200, '<html>login</html>');
  Servidor.Programar(200, '[]');
  Servidor.Programar(204);
  EsperaErro(procedure begin ChamarSistemas end, 502, 'interno', 'HTML em 502');
  EsperaErro(procedure begin ChamarSistemas end, 200, 'interno', 'HTML em 200');
  EsperaErro(procedure begin ChamarSistemas end, 200, 'interno', 'JSON que não é objeto');
  EsperaErro(procedure begin ChamarSistemas end, 204, 'interno', '204 onde se espera corpo');

  Servidor.Zerar;
  Servidor.Programar(302, '', BASE + '/outro');
  Servidor.Programar(200, '{"sistemas":[]}');
  EsperaErro(procedure begin ChamarSistemas end, 302, 'interno', 'redirecionamento');
  Verificar(Servidor.Chamadas.Count = 1, 'redirecionamento não é seguido');

  Servidor.Zerar;
  Servidor.Programar(200, '{"sistemas":[]}', '', 7000); // o WinHTTP estoura em degraus de ~4 s
  LRapido := TZeroDLQ.Create(BASE, CHAVE, 300);
  try
    try
      LRapido.Sistemas.Free;
      Verificar(False, 'deveria estourar o tempo');
    except
      on E: Exception do
      begin
        Writeln('Timeout levantou ', E.ClassName);
        Verificar(not (E is EZeroDLQ) and not Contem(E.Message, 'xxxxxxxx'), 'exceção de timeout');
      end;
    end;
  finally
    LRapido.Free;
  end;
end;

// Opcional: aponte para um servidor HTTPS com certificado inválido (ver README).
procedure TestarCertificadoInvalido;
var
  LUrl: string;
  LApi: TZeroDLQ;
begin
  LUrl := GetEnvironmentVariable('ZERODLQ_TESTE_TLS_URL');
  if LUrl = '' then
  begin
    Writeln('certificado inválido: NÃO testado (defina ZERODLQ_TESTE_TLS_URL)');
    Exit;
  end;
  LApi := TZeroDLQ.Create(LUrl, CHAVE, 5000);
  try
    try
      LApi.Sistemas.Free;
      Verificar(False, 'certificado inválido foi ACEITO');
    except
      on E: EZeroDLQ do
        Verificar(False, 'certificado inválido foi ACEITO: ' + E.Message);
      on E: Exception do
      begin
        // Confira na mensagem que o motivo é o certificado.
        Writeln('certificado inválido recusado: ', E.ClassName, ': ', E.Message);
        Verificar(not Contem(E.Message, 'xxxxxxxx'), 'chave na exceção de certificado');
      end;
    end;
  finally
    LApi.Free;
  end;
end;

// Cada grupo isolado: uma exceção inesperada em um não esconde o resultado dos outros.
procedure Rodar(const ANome: string; const ATeste: TProc);
begin
  try
    Servidor.Zerar;
    ATeste();
  except
    on E: Exception do
    begin
      Inc(Falharam);
      Writeln('FALHOU com exceção em ', ANome, ': ', E.ClassName, ': ', E.Message);
    end;
  end;
end;

begin
  try
    Servidor := TServidorFalso.Create;
    Api := TZeroDLQ.Create(BASE + '/', CHAVE);
    try
      Rodar('construção', TestarConstrucao);
      Rodar('inclusão e status', TestarInclusaoEStatus);
      Rodar('guid', TestarGuid);
      Rodar('consultas', TestarConsultas);
      Rodar('resumo', TestarResumo);
      Rodar('certificado inválido', TestarCertificadoInvalido);
      Rodar('erros', TestarErros);
    finally
      Api.Free;
      Servidor.Free;
    end;
  except
    on E: Exception do
    begin
      Inc(Falharam);
      Writeln('FALHOU com exceção: ', E.ClassName, ': ', E.Message);
    end;
  end;
  Writeln(Format('%d verificações passaram, %d falharam', [Passaram, Falharam]));
  if Falharam > 0 then
    ExitCode := 1;
end.
