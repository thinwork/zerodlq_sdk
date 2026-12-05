// Registrar uma falha de um consumidor de fila.
program IncluirFalha;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.DateUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Falha, Resposta: TJSONObject;
begin
  Api := CriarCliente;
  Falha := TJSONObject.Create;
  try
    Falha.AddPair('tipo_origem', 'kafka');
    Falha.AddPair('origem', 'exemplo.pedidos');
    Falha.AddPair('grupo', 'grupo-exemplo');
    Falha.AddPair('particao', TJSONNumber.Create(0));
    Falha.AddPair('offset_origem', TJSONNumber.Create(1));
    Falha.AddPair('chave', 'PEDIDO-000');
    Falha.AddPair('mensagem',
      '{"pedido":"PEDIDO-000","cliente":{"cpf":"000.000.000-00","email":"cliente@exemplo.invalid"}}');
    Falha.AddPair('erro_classe', 'ErroDeValidacao');
    Falha.AddPair('erro_mensagem', 'campo valor ausente');
    Falha.AddPair('tentativas', TJSONNumber.Create(3));
    Falha.AddPair('ocorrido_em', DateToISO8601(TTimeZone.Local.ToUniversalTime(Now)));

    Resposta := Api.IncluirFalha(Falha);
    try
      Writeln(Resposta.Values['guid'].Value, ' ', Resposta.Values['status'].Value);
    finally
      Resposta.Free;
    end;
  finally
    Falha.Free;
    Api.Free;
  end;
end.
