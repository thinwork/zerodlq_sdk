// Capturar a falha de um job sem perder o erro original se o registro também falhar.
program CapturarNoJob;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

procedure ProcessarLinha(const ALinha: string);
begin
  raise Exception.Create('registro não encontrado na linha ' + ALinha);
end;

// Nunca levanta exceção: quem chama continua com o erro original.
procedure Registrar(const ALinha: string; AErro: Exception);
var
  Api: TZeroDLQ;
  Falha: TJSONObject;
begin
  try
    Api := CriarCliente;
    Falha := TJSONObject.Create;
    try
      Falha.AddPair('tipo_origem', 'job');
      Falha.AddPair('origem', 'job-exemplo');
      Falha.AddPair('id_origem', 'execucao-000');
      Falha.AddPair('mensagem', 'linha ' + ALinha);
      Falha.AddPair('erro_classe', AErro.ClassName);
      Falha.AddPair('erro_mensagem', AErro.Message);
      Api.IncluirFalha(Falha).Free;
    finally
      Falha.Free;
      Api.Free;
    end;
  except
    // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
    // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
    on E: Exception do
      Writeln(ErrOutput, 'não foi possível registrar no ZeroDLQ: ', E.Message);
  end;
end;

begin
  try
    ProcessarLinha('1');
  except
    on E: Exception do
    begin
      Registrar('1', E);
      raise; // o job continua falhando, com o erro original
    end;
  end;
end.
