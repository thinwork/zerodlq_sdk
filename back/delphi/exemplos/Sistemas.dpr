// Último contato de cada sistema que a chave enxerga.
program Sistemas;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Lista: TJSONArray;
  I: Integer;
begin
  Api := CriarCliente;
  try
    Lista := Api.Sistemas;
    try
      for I := 0 to Lista.Count - 1 do
        Writeln(Lista.Items[I].ToJSON);
    finally
      Lista.Free;
    end;
  finally
    Api.Free;
  end;
end.
