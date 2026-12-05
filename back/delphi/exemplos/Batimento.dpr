// Avisar a cada 5 minutos que o processo que captura as falhas está vivo.
// Em produção, rode dentro desse mesmo processo (em uma thread ou timer).
program Batimento;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
begin
  Api := CriarCliente;
  try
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
  finally
    Api.Free;
  end;
end.
