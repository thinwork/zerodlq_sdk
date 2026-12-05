// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
program ConsultarEDetalhar;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Filtros, Detalhe: TJSONObject;
  Primeiro: string;
begin
  Api := CriarCliente;
  Filtros := Periodo(7);
  try
    Filtros.AddPair('status', TJSONArray.Create.Add(TZeroDLQStatus.Aberto));
    Primeiro := '';
    Api.ConsultarTodas(Filtros,
      function(AFalha: TJSONObject): Boolean
      begin
        if Primeiro = '' then
          Primeiro := AFalha.Values['guid'].Value;
        Writeln(AFalha.Values['guid'].Value, ' ', AFalha.Values['origem'].Value, ' ',
          AFalha.Values['erro_mensagem'].Value);
        Result := True; // False para parar
      end);

    if Primeiro <> '' then
    begin
      Detalhe := Api.Detalhe(Primeiro);
      try
        Writeln(Detalhe.Values['historico'].ToJSON);
      finally
        Detalhe.Free;
      end;
    end;
  finally
    Filtros.Free;
    Api.Free;
  end;
end.
