// Resumo das últimas 24 horas: totais, causas que mais se repetem e falhas abertas.
program Resumo;

{$APPTYPE CONSOLE}

uses
  System.SysUtils, System.JSON,
  ZeroDLQ in '..\src\ZeroDLQ.pas',
  ExemploComum in 'ExemploComum.pas';

var
  Api: TZeroDLQ;
  Filtros: TJSONObject;
  Dados: TZeroDLQResumo;
  I: Integer;
begin
  Api := CriarCliente;
  Filtros := Periodo(1);
  try
    // Opcionais: Filtros.AddPair('sistema', 'sistema-exemplo');
    //            Filtros.AddPair('tipo_origem', 'kafka');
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
    Api.Free;
  end;
end.
