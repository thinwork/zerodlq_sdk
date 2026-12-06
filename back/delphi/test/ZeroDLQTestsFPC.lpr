// SPDX-License-Identifier: Apache-2.0
// Testes do cliente no Free Pascal / Lazarus, contra um servidor falso em 127.0.0.1.
// Nada sai da máquina. Termina com ExitCode 1 se algo falhar.
// O Delphi usa ZeroDLQTests.dpr.
program ZeroDLQTestsFPC;

{$MODE DELPHI}{$H+}
{$MODESWITCH NESTEDPROCVARS}
{$CODEPAGE UTF8}
{$APPTYPE CONSOLE}

uses
  // O projeto .lpi define LAZ_UTF8: os mesmos testes no modo UTF-8 de um programa Lazarus.
  {$IFDEF LAZ_UTF8} LazUTF8, {$ENDIF}
  SysUtils, Classes, fphttpserver, HTTPDefs, fpjson, jsonparser, fpjsonrtti,
  ZeroDLQ in '../src/ZeroDLQ.pas';

const
  PORTA = 18791;
  BASE = 'http://127.0.0.1:18791';
  CHAVE = 'zdlq_xxxxxxxx';
  GUID = '00000000-0000-0000-0000-000000000000';

type
  TChamada = record
    Metodo, Alvo, Autorizacao, TipoConteudo: string;
    Corpo: UTF8String;
  end;

  TResposta = record
    Status: Integer;
    Corpo: UTF8String;
    Destino: string;
    EsperaMs: Integer;
  end;

  // O TFPHTTPServer não publica Address; sem ele o servidor abriria em todas as interfaces.
  TServidorLocal = class(TFPHTTPServer)
  public
    property Address;
  end;

  TServidorFalso = class(TThread)
  private
    FServidor: TServidorLocal;
    FProxima: Integer;
    procedure Atender(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
      var AResponse: TFPHTTPConnectionResponse);
  protected
    procedure Execute; override;
  public
    Erro: string;
    Chamadas: array of TChamada;
    Respostas: array of TResposta;
    constructor Create;
    procedure Programar(AStatus: Integer; const ACorpo: UTF8String = ''; const ADestino: string = '';
      AEsperaMs: Integer = 0);
    procedure Zerar;
  end;

var
  Servidor: TServidorFalso;
  Api: TZeroDLQ;
  Passaram, Falharam: Integer;

constructor TServidorFalso.Create;
begin
  FServidor := TServidorLocal.Create(nil);
  FServidor.Address := '127.0.0.1';
  FServidor.Port := PORTA;
  FServidor.OnRequest := Atender;
  inherited Create(False);
end;

procedure TServidorFalso.Execute;
begin
  try
    FServidor.Active := True; // bloqueia atendendo
  except
    on E: Exception do
      Erro := E.Message;
  end;
end;

procedure TServidorFalso.Atender(Sender: TObject; var ARequest: TFPHTTPConnectionRequest;
  var AResponse: TFPHTTPConnectionResponse);
var
  LChamada: TChamada;
  LResposta: TResposta;
  LCorpo: string;
  LSaida: TMemoryStream;
begin
  LChamada.Metodo := ARequest.Method;
  LChamada.Alvo := ARequest.URL; // como veio no fio, sem decodificar
  LChamada.Autorizacao := ARequest.Authorization;
  LChamada.TipoConteudo := ARequest.ContentType;
  LCorpo := ARequest.Content;
  LChamada.Corpo := '';
  SetLength(LChamada.Corpo, Length(LCorpo));
  if LCorpo <> '' then
    Move(LCorpo[1], LChamada.Corpo[1], Length(LCorpo));
  SetLength(Chamadas, Length(Chamadas) + 1);
  Chamadas[High(Chamadas)] := LChamada;

  if FProxima >= Length(Respostas) then
  begin
    AResponse.Code := 599; // requisição que o teste não previu
    Exit;
  end;
  LResposta := Respostas[FProxima];
  Inc(FProxima);
  if LResposta.EsperaMs > 0 then
    Sleep(LResposta.EsperaMs);
  AResponse.Code := LResposta.Status;
  if LResposta.Destino <> '' then
    AResponse.Location := LResposta.Destino;
  AResponse.ContentType := 'application/json';
  if LResposta.Corpo <> '' then
  begin
    LSaida := TMemoryStream.Create;
    LSaida.WriteBuffer(LResposta.Corpo[1], Length(LResposta.Corpo));
    LSaida.Position := 0;
    AResponse.ContentStream := LSaida;
    AResponse.FreeContentStream := True;
    AResponse.ContentLength := LSaida.Size;
  end;
end;

procedure TServidorFalso.Programar(AStatus: Integer; const ACorpo: UTF8String; const ADestino: string;
  AEsperaMs: Integer);
var
  LResposta: TResposta;
begin
  LResposta.Status := AStatus;
  LResposta.Corpo := ACorpo;
  LResposta.Destino := ADestino;
  LResposta.EsperaMs := AEsperaMs;
  SetLength(Respostas, Length(Respostas) + 1);
  Respostas[High(Respostas)] := LResposta;
end;

procedure TServidorFalso.Zerar;
begin
  Chamadas := nil;
  Respostas := nil;
  FProxima := 0;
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

function Json(const ATexto: UTF8String): TJSONObject;
begin
  Result := GetJSON(ATexto) as TJSONObject;
end;

function Periodo: TJSONObject;
begin
  Result := Json('{"de":"2000-01-01T00:00:00+03:00","ate":"2000-01-02T00:00:00Z"}');
end;

procedure Recusa(const AUrl, AChave, ADescricao: string);
begin
  try
    TZeroDLQ.Create(AUrl, AChave).Free;
    Verificar(False, 'deveria recusar: ' + ADescricao);
  except
    on E: EArgumentException do
      Verificar(not Contem(E.Message, 'xxxxxxxx'), 'chave na mensagem de erro: ' + ADescricao);
  end;
end;

procedure EsperaErroEmSistemas(AStatus: Integer; const AErro, ADescricao: string);
begin
  try
    Api.Sistemas.Free;
    Verificar(False, 'deveria dar erro: ' + ADescricao);
  except
    on E: EZeroDLQ do
      Verificar((E.Status = AStatus) and (E.Erro = AErro),
        Format('%s: veio %d %s', [ADescricao, E.Status, E.Erro]));
  end;
end;

procedure TestarConstrucao;
const
  URLS_RUINS: array[0..11] of string = ('', 'api.exemplo.invalid', 'http://api.exemplo.invalid',
    'ftp://api.exemplo.invalid', 'https://usuario@api.exemplo.invalid', 'https://api.exemplo.invalid?a=1',
    'https://api.exemplo.invalid\x', 'https://api exemplo.invalid', 'http://localhost.exemplo.invalid',
    'http://localhost:', 'http://127.0.0.1:80x', 'https://');
  URLS_BOAS: array[0..5] of string = ('https://api.exemplo.invalid/', 'HTTPS://api.exemplo.invalid:8443/base',
    'http://localhost:1', 'http://127.0.0.1', 'http://[::1]:8080/base', 'https://api.exemplo.invalid/a@b');
var
  LUrl: string;
  LStreamer: TJSONStreamer;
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
  Recusa(BASE, 'zdlq_xxxxxxxxç', 'não ASCII');

  LStreamer := TJSONStreamer.Create(nil);
  try
    Verificar(not Contem(LStreamer.ObjectToJSONString(Api), 'xxxxxxxx'), 'chave na serialização do cliente');
  finally
    LStreamer.Free;
  end;
  Verificar(not Contem(Api.ToString, 'xxxxxxxx'), 'chave no ToString');
end;

procedure TestarInclusaoEStatus;
var
  LFalha, LEnviado, LResposta: TJSONObject;
  LTexto: UTF8String;
begin
  // c cedilha, aspas, quebra de linha, tabulação, controle, euro e um caractere fora do BMP
  LTexto := UTF8Encode(UnicodeString(WideChar($E7)) + ' "a"'#10#9#1 + WideChar($20AC) +
    WideChar($D83D) + WideChar($DE00));
  Servidor.Zerar;
  Servidor.Programar(201, '{"guid":"' + GUID + '","status":1}');
  LFalha := TJSONObject.Create;
  try
    LFalha.Add('tipo_origem', 'job');
    LFalha.Add('mensagem', LTexto);
    LFalha.Add('erro_mensagem', 'registro não encontrado');
    LResposta := Api.IncluirFalha(LFalha);
    try
      Verificar(LResposta.Strings['guid'] = GUID, 'guid da resposta');
    finally
      LResposta.Free;
    end;
  finally
    LFalha.Free;
  end;
  Verificar((Servidor.Chamadas[0].Metodo = 'POST') and (Servidor.Chamadas[0].Alvo = '/v1/mensagens'),
    'caminho da inclusão: ' + Servidor.Chamadas[0].Alvo);
  Verificar(Servidor.Chamadas[0].Autorizacao = 'Bearer ' + CHAVE, 'cabeçalho Authorization');
  Verificar(Length(Servidor.Chamadas) = 1, 'uma inclusão, uma requisição');
  Verificar(Servidor.Chamadas[0].TipoConteudo = 'application/json', 'Content-Type');
  LEnviado := Json(Servidor.Chamadas[0].Corpo);
  try
    Verificar(LEnviado.Find('mensagem').AsString = LTexto, 'corpo UTF-8 chega íntegro');
    Verificar(LEnviado.Find('erro_mensagem').AsString = UTF8Encode(UnicodeString('registro não encontrado')),
      'literal com acento no código-fonte');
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
  Verificar((Servidor.Chamadas[0].Metodo = 'PATCH') and
    (Servidor.Chamadas[0].Alvo = '/v1/mensagens/' + GUID + '/status'), 'PATCH');
  Verificar(Contem(string(Servidor.Chamadas[0].Corpo), '"motivo"'), 'corpo do PATCH');

  // Acentos na resposta, em UTF-8 e em \u.
  Servidor.Zerar;
  Servidor.Programar(200, UTF8Encode(UnicodeString('{"a":"ç€","b":"ç€"}')));
  LResposta := Api.Detalhe(GUID);
  try
    LTexto := UTF8Encode(UnicodeString(WideChar($E7)) + WideChar($20AC));
    Verificar(LResposta.Find('a').AsString = LTexto, 'resposta UTF-8');
    Verificar(LResposta.Find('b').AsString = LTexto, 'resposta com \u');
  finally
    LResposta.Free;
  end;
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
  Verificar(Length(Servidor.Chamadas) = 0, 'guid inválido não chega ao servidor');
end;

procedure TestarConsultas;
var
  LFiltros: TJSONObject;
  LLista: TJSONArray;
  LAlvo, LVistos: string;
  LContinuar: Boolean;

  function Juntar(AFalha: TJSONObject): Boolean;
  begin
    LVistos := LVistos + AFalha.Strings['guid'];
    Result := LContinuar;
  end;

begin
  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[],"proximo_cursor":null}');
  LFiltros := Json('{"de":"2000-01-01T00:00:00+03:00","status":[1,2],"limite":10,"origem":null,"grupo":""}');
  try
    LFiltros.Add('correlation_id', 'a&b c+ç');
    Api.Consultar(LFiltros).Free;
  finally
    LFiltros.Free;
  end;
  LAlvo := Servidor.Chamadas[0].Alvo;
  Verificar(Contem(LAlvo, '/v1/mensagens?de='), 'caminho da consulta: ' + LAlvo);
  Verificar(Contem(LAlvo, '%2B03'), '+ do fuso codificado: ' + LAlvo);
  Verificar(Contem(LAlvo, 'correlation_id=a%26b%20c%2B%C3%A7'), 'caracteres especiais: ' + LAlvo);
  Verificar(Contem(LAlvo, 'status=1%2C2'), 'lista de status: ' + LAlvo);
  Verificar(Contem(LAlvo, 'limite=10'), 'limite');
  Verificar(not Contem(LAlvo, 'origem=') and not Contem(LAlvo, 'grupo='), 'vazios omitidos');
  Verificar(Servidor.Chamadas[0].Corpo = '', 'GET sem corpo');

  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[{"guid":"a"}],"proximo_cursor":"c2"}');
  Servidor.Programar(200, '{"itens":[{"guid":"b"}],"proximo_cursor":null}');
  LVistos := '';
  LContinuar := True;
  LFiltros := Periodo;
  try
    Api.ConsultarTodas(LFiltros, Juntar);
    Verificar(LFiltros.Find('cursor') = nil, 'filtros de quem chamou não mudam');
  finally
    LFiltros.Free;
  end;
  Verificar(LVistos = 'ab', 'todas as páginas: ' + LVistos);
  Verificar(Length(Servidor.Chamadas) = 2, 'duas requisições');
  Verificar(Contem(Servidor.Chamadas[1].Alvo, 'cursor=c2') and Contem(Servidor.Chamadas[1].Alvo, 'de=2000'),
    'cursor e filtros na segunda página');

  Servidor.Zerar;
  Servidor.Programar(200, '{"itens":[{"guid":"a"},{"guid":"b"}],"proximo_cursor":"c2"}');
  LVistos := '';
  LContinuar := False;
  LFiltros := Periodo;
  try
    Api.ConsultarTodas(LFiltros, Juntar);
  finally
    LFiltros.Free;
  end;
  Verificar((Length(Servidor.Chamadas) = 1) and (LVistos = 'a'), 'False interrompe');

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
  Verificar(Servidor.Chamadas[0].Alvo = '/v1/mensagens/' + GUID, 'caminho do detalhe');
  Verificar(Contem(Servidor.Chamadas[1].Alvo, '/v1/falhas-agrupadas?'), 'caminho de agrupadas');
  Verificar(Servidor.Chamadas[2].Alvo = '/v1/sistemas', 'caminho de sistemas');

  Servidor.Zerar;
  Servidor.Programar(204);
  Api.Batimento;
  Verificar((Servidor.Chamadas[0].Metodo = 'POST') and (Servidor.Chamadas[0].Alvo = '/v1/batimento'), 'batimento');
  Verificar(Servidor.Chamadas[0].Corpo = '', 'batimento sem corpo');
  Verificar(Servidor.Chamadas[0].TipoConteudo = '', 'batimento sem Content-Type');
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
  LAlvo := Servidor.Chamadas[0].Alvo;
  Verificar(Contem(LAlvo, '/v1/resumo?de='), 'caminho do resumo: ' + LAlvo);
  Verificar(Contem(LAlvo, '%2B03'), '+ do fuso codificado: ' + LAlvo);
  Verificar(Contem(LAlvo, 'sistema=sistema-exemplo') and Contem(LAlvo, 'tipo_origem=kafka'), 'filtros opcionais: ' + LAlvo);
  Verificar(not Contem(LAlvo, 'status') and not Contem(LAlvo, 'limite') and not Contem(LAlvo, 'cursor'), 'sem status, limite nem cursor');
  Verificar(Servidor.Chamadas[0].Metodo = 'GET', 'GET');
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
  LAlvo := Servidor.Chamadas[0].Alvo;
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
  Verificar(Length(Servidor.Chamadas) = 1, 'consulta_pesada não é repetida');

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
  Verificar(Length(Servidor.Chamadas) = 0, 'filtro inválido não chega ao servidor');
end;

procedure TestarErros;
var
  LRapido: TZeroDLQ;
  LInicio: QWord;
begin
  Servidor.Zerar;
  Servidor.Programar(400, UTF8Encode(UnicodeString('{"erro":"validacao","mensagem":"Campos inválidos.",' +
    '"campos":[{"campo":"particao","problema":"obrigatório"}]}')));
  try
    Api.Sistemas.Free;
    Verificar(False, 'deveria dar erro de validação');
  except
    on E: EZeroDLQ do
      Verificar((E.Status = 400) and (E.Erro = 'validacao') and (E.Message = 'Campos inválidos.') and
        (Length(E.Campos) = 1) and (E.Campos[0].Campo = 'particao') and
        (E.Campos[0].Problema = 'obrigatório'), 'campos do erro: ' + E.Message);
  end;

  Servidor.Zerar;
  Servidor.Programar(502, '<html>bad gateway</html>');
  Servidor.Programar(200, '<html>login</html>');
  Servidor.Programar(200, '[]');
  Servidor.Programar(200, '');
  Servidor.Programar(204);
  EsperaErroEmSistemas(502, 'interno', 'HTML em 502');
  EsperaErroEmSistemas(200, 'interno', 'HTML em 200');
  EsperaErroEmSistemas(200, 'interno', 'JSON que não é objeto');
  EsperaErroEmSistemas(200, 'interno', 'corpo vazio');
  EsperaErroEmSistemas(204, 'interno', '204 onde se espera corpo');

  Servidor.Zerar;
  Servidor.Programar(302, '', BASE + '/outro');
  Servidor.Programar(200, '{"sistemas":[]}');
  EsperaErroEmSistemas(302, 'interno', 'redirecionamento 302');
  Verificar(Length(Servidor.Chamadas) = 1, 'redirecionamento não é seguido');

  Servidor.Zerar;
  Servidor.Programar(307, '', BASE + '/outro');
  Servidor.Programar(200, '{}');
  try
    Api.IncluirFalha(nil).Free;
    Verificar(False, 'deveria dar erro em 307');
  except
    on E: EZeroDLQ do
      Verificar(E.Status = 307, 'POST com 307');
  end;
  Verificar(Length(Servidor.Chamadas) = 1, 'POST não é reenviado');

  // Deixe por último: o servidor falso fica ocupado.
  // O WinHTTP aplica o limite de espera em degraus de alguns segundos (medido: ~4 s).
  Servidor.Zerar;
  Servidor.Programar(200, '{"sistemas":[]}', '', 7000);
  LRapido := TZeroDLQ.Create(BASE, CHAVE, 300);
  try
    LInicio := GetTickCount64;
    try
      LRapido.Sistemas.Free;
      Verificar(False, 'deveria estourar o tempo');
    except
      on E: EZeroDLQTransporte do
      begin
        Verificar((E.Codigo = 12002) and not Contem(E.Message, 'xxxxxxxx'), 'timeout: ' + E.Message);
        Verificar(GetTickCount64 - LInicio < 6000, 'timeout respeitado');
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
      on E: EZeroDLQTransporte do
      begin
        Writeln('certificado inválido recusado: ', E.Message);
        // 12175 = ERROR_WINHTTP_SECURE_FAILURE
        Verificar((E.Codigo = 12175) and not Contem(E.Message, 'xxxxxxxx'), 'certificado inválido: ' + E.Message);
      end;
      on E: Exception do
        Verificar(False, 'certificado inválido: veio ' + E.ClassName + ' ' + E.Message);
    end;
  finally
    LApi.Free;
  end;
end;

// Cada grupo isolado: uma exceção inesperada em um não esconde o resultado dos outros.
procedure Rodar(const ANome: string; ATeste: TProcedure);
begin
  try
    Servidor.Zerar;
    ATeste;
  except
    on E: Exception do
    begin
      Inc(Falharam);
      Writeln('FALHOU com exceção em ', ANome, ': ', E.ClassName, ': ', E.Message);
    end;
  end;
end;

begin
  Servidor := TServidorFalso.Create;
  Sleep(500);
  if Servidor.Erro <> '' then
  begin
    Writeln('FALHOU ao abrir a porta ', PORTA, ': ', Servidor.Erro);
    Halt(1);
  end;
  Api := TZeroDLQ.Create(BASE + '/', CHAVE);
  Writeln('página de código padrão: ', DefaultSystemCodePage);
  Rodar('construção', TestarConstrucao);
  Rodar('inclusão e status', TestarInclusaoEStatus);
  Rodar('guid', TestarGuid);
  Rodar('consultas', TestarConsultas);
  Rodar('resumo', TestarResumo);
  Rodar('certificado inválido', TestarCertificadoInvalido);
  Rodar('erros', TestarErros);
  Api.Free;
  Writeln(Format('%d verificações passaram, %d falharam', [Passaram, Falharam]));
  // shortcut: o servidor falso não é desligado; o processo termina com ele escutando.
  if Falharam > 0 then
    Halt(1);
  Halt(0);
end.
