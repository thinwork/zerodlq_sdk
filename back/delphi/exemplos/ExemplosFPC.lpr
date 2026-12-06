// Exemplos para Free Pascal e Lazarus. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
// Uso: ExemplosFPC incluir | alterar <guid> | consultar | agrupadas | batimento | job | sistemas | resumo
// Os exemplos para Delphi são os arquivos .dpr desta pasta.
program ExemplosFPC;

{$MODE DELPHI}{$H+}
{$MODESWITCH NESTEDPROCVARS}
{$CODEPAGE UTF8}
{$APPTYPE CONSOLE}

uses
  SysUtils, DateUtils, fpjson,
  ZeroDLQ in '../src/ZeroDLQ.pas';

var
  Api: TZeroDLQ;

function AgoraUtc: TDateTime;
begin
  Result := LocalTimeToUniversal(Now);
end;

// Filtros com os últimos ADias.
function Periodo(ADias: Integer): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('de', DateToISO8601(IncDay(AgoraUtc, -ADias)));
  Result.Add('ate', DateToISO8601(AgoraUtc));
end;

// Registrar uma falha de um consumidor de fila.
procedure Incluir;
var
  Falha, Resposta: TJSONObject;
begin
  Falha := TJSONObject.Create;
  try
    Falha.Add('tipo_origem', 'kafka');
    Falha.Add('origem', 'exemplo.pedidos');
    Falha.Add('grupo', 'grupo-exemplo');
    Falha.Add('particao', 0);
    Falha.Add('offset_origem', 1);
    Falha.Add('chave', 'PEDIDO-000');
    Falha.Add('mensagem',
      '{"pedido":"PEDIDO-000","cliente":{"cpf":"000.000.000-00","email":"cliente@exemplo.invalid"}}');
    Falha.Add('erro_classe', 'ErroDeValidacao');
    Falha.Add('erro_mensagem', 'campo valor ausente');
    Falha.Add('tentativas', 3);
    Falha.Add('ocorrido_em', DateToISO8601(AgoraUtc));

    Resposta := Api.IncluirFalha(Falha);
    try
      Writeln(Resposta.Strings['guid'], ' ', Resposta.Integers['status']);
    finally
      Resposta.Free;
    end;
  finally
    Falha.Free;
  end;
end;

// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
procedure Alterar(const AGuid: string);
var
  Mudanca, Resposta: TJSONObject;
begin
  Mudanca := TJSONObject.Create;
  try
    Mudanca.Add('status', TZeroDLQStatus.Reprocessado);
    Mudanca.Add('motivo', 'reenviado após correção do cadastro');
    Mudanca.Add('usuario', 'usuario.exemplo');
    try
      Resposta := Api.AlterarStatus(AGuid, Mudanca);
      try
        Writeln(Resposta.Integers['status_anterior'], ' -> ', Resposta.Integers['status']);
      finally
        Resposta.Free;
      end;
    except
      on E: EZeroDLQ do
        if E.Erro = 'transicao_invalida' then
          Writeln('a falha já está em um status que não permite essa mudança')
        else
          raise;
    end;
  finally
    Mudanca.Free;
  end;
end;

// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
procedure ConsultarEDetalhar;
var
  Filtros, Detalhe: TJSONObject;
  Primeiro: string;

  function Mostrar(AFalha: TJSONObject): Boolean;
  begin
    if Primeiro = '' then
      Primeiro := AFalha.Strings['guid'];
    Writeln(AFalha.Strings['guid'], ' ', AFalha.Strings['origem'], ' ', AFalha.Strings['erro_mensagem']);
    Result := True; // False para parar
  end;

begin
  Primeiro := '';
  Filtros := Periodo(7);
  try
    Filtros.Add('status', TJSONArray.Create([TZeroDLQStatus.Aberto]));
    Api.ConsultarTodas(Filtros, Mostrar);
  finally
    Filtros.Free;
  end;
  if Primeiro = '' then
    Exit;
  Detalhe := Api.Detalhe(Primeiro);
  try
    Writeln(Detalhe.Arrays['historico'].AsJSON);
  finally
    Detalhe.Free;
  end;
end;

// Causas que mais se repetem nos últimos 30 dias.
procedure Agrupadas;
var
  Filtros: TJSONObject;
  Grupos: TJSONArray;
  I: Integer;
begin
  Filtros := Periodo(30);
  try
    Filtros.Add('limite', 10);
    Grupos := Api.Agrupadas(Filtros);
    try
      for I := 0 to Grupos.Count - 1 do
        Writeln(Grupos.Items[I].AsJSON);
    finally
      Grupos.Free;
    end;
  finally
    Filtros.Free;
  end;
end;

// Avisar a cada 5 minutos. Em produção, rode no mesmo processo que captura as falhas.
procedure Batimento;
begin
  while True do
  begin
    try
      Api.Batimento;
    except
      on E: Exception do
        Writeln('batimento falhou: ', E.Message);
    end;
    Sleep(5 * 60 * 1000);
  end;
end;

// Nunca levanta exceção: quem chama continua com o erro original.
procedure Registrar(AErro: Exception);
var
  Falha: TJSONObject;
begin
  try
    Falha := TJSONObject.Create;
    try
      Falha.Add('tipo_origem', 'job');
      Falha.Add('origem', 'job-exemplo');
      Falha.Add('id_origem', 'execucao-000');
      Falha.Add('mensagem', 'linha 1');
      Falha.Add('erro_classe', AErro.ClassName);
      Falha.Add('erro_mensagem', AErro.Message);
      Api.IncluirFalha(Falha).Free;
    finally
      Falha.Free;
    end;
  except
    // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
    // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
    on E: Exception do
      Writeln(ErrOutput, 'não foi possível registrar no ZeroDLQ: ', E.Message);
  end;
end;

// Capturar a falha de um job sem perder o erro original se o registro também falhar.
procedure Job;
begin
  try
    raise Exception.Create('registro não encontrado na linha 1');
  except
    on E: Exception do
    begin
      Registrar(E);
      raise; // o job continua falhando, com o erro original
    end;
  end;
end;

// Último contato de cada sistema que a chave enxerga.
procedure Sistemas;
var
  Lista: TJSONArray;
  I: Integer;
begin
  Lista := Api.Sistemas;
  try
    for I := 0 to Lista.Count - 1 do
      Writeln(Lista.Items[I].AsJSON);
  finally
    Lista.Free;
  end;
end;

// Resumo das últimas 24 horas: totais, causas que mais se repetem e falhas abertas.
procedure Resumo;
var
  Filtros: TJSONObject;
  Dados: TZeroDLQResumo;
  I: Integer;
begin
  Filtros := Periodo(1);
  try
    // Opcionais: Filtros.Add('sistema', 'sistema-exemplo'); Filtros.Add('tipo_origem', 'kafka');
    try
      Dados := Api.Resumo(Filtros);
      Writeln(Dados.Total, ' falhas (', Dados.TotalAnterior, ' no período anterior), balde de ', Dados.Intervalo);
      for I := 0 to High(Dados.PorClasse) do
        Writeln('  ', Dados.PorClasse[I].ErroClasse, ': ', Dados.PorClasse[I].Total);
      // Vazio até a API calcular as abertas pela primeira vez.
      Writeln('abertas: ', Dados.Abertas.Total, ' (', Dados.Abertas.SemResponsavel,
        ' sem responsável), calculado em ', Dados.Abertas.CalculadoEm);
      for I := 0 to High(Dados.Abertas.PorIdade) do
        Writeln('  ', Dados.Abertas.PorIdade[I].Faixa, ': ', Dados.Abertas.PorIdade[I].S1, ' em aberto, ',
          Dados.Abertas.PorIdade[I].S2, ' reprocessadas');
    except
      on E: EZeroDLQ do
        if E.Erro = 'consulta_pesada' then
          Writeln('período grande demais para o resumo: use uma janela menor')
        else
          raise;
    end;
  finally
    Filtros.Free;
  end;
end;

var
  Comando: string;
begin
  // Textos em UTF-8, como em uma aplicação Lazarus.
  SetMultiByteConversionCodePage(CP_UTF8);
  Comando := ParamStr(1);
  Api := TZeroDLQ.Create(GetEnvironmentVariable('ZERODLQ_URL'), GetEnvironmentVariable('ZERODLQ_CHAVE'));
  try
    if Comando = 'incluir' then Incluir
    else if Comando = 'alterar' then Alterar(ParamStr(2))
    else if Comando = 'consultar' then ConsultarEDetalhar
    else if Comando = 'agrupadas' then Agrupadas
    else if Comando = 'batimento' then Batimento
    else if Comando = 'job' then Job
    else if Comando = 'sistemas' then Sistemas
    else if Comando = 'resumo' then Resumo
    else Writeln('uso: ExemplosFPC incluir | alterar <guid> | consultar | agrupadas | batimento | job | sistemas | resumo');
  finally
    Api.Free;
  end;
end.
