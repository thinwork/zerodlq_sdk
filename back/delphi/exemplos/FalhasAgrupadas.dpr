// Causas que mais se repetem nos últimos 30 dias.
program FalhasAgrupadas;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Filtros: TJSONObject;
  Grupos: TJSONArray;
  I: Integer;
begin
  Api := CriarCliente;
  Filtros := Periodo(30);
  try
    Filtros.AddPair('limite', TJSONNumber.Create(10));
    Grupos := Api.Agrupadas(Filtros);
    try
      for I := 0 to Grupos.Count - 1 do
        Writeln(Grupos.Items[I].ToJSON);
    finally
      Grupos.Free;
    end;
  finally
    Filtros.Free;
    Api.Free;
  end;
end.
