// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: AlterarStatus <guid>
program AlterarStatus;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Mudanca, Resposta: TJSONObject;
begin
  Api := CriarCliente;
  Mudanca := TJSONObject.Create;
  try
    Mudanca.AddPair('status', TJSONNumber.Create(TZeroDLQStatus.Reprocessado));
    Mudanca.AddPair('motivo', 'reenviado após correção do cadastro');
    Mudanca.AddPair('usuario', 'usuario.exemplo');
    try
      Resposta := Api.AlterarStatus(ParamStr(1), Mudanca);
      try
        Writeln(Resposta.Values['status_anterior'].Value, ' -> ', Resposta.Values['status'].Value);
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
    Api.Free;
  end;
end.
