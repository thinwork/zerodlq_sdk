// Cliente usado pelos exemplos. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
unit ExemploComum;

interface

uses
  System.JSON, ZeroDLQ;

function CriarCliente: TZeroDLQ;
/// Filtros com os últimos ADias, no formato aceito pela consulta.
function Periodo(ADias: Integer): TJSONObject;

implementation

uses
  System.SysUtils, System.DateUtils;

function CriarCliente: TZeroDLQ;
begin
  Result := TZeroDLQ.Create(GetEnvironmentVariable('ZERODLQ_URL'),
    GetEnvironmentVariable('ZERODLQ_CHAVE'));
end;

function Periodo(ADias: Integer): TJSONObject;
var
  LAte: TDateTime;
begin
  LAte := TTimeZone.Local.ToUniversalTime(Now);
  Result := TJSONObject.Create;
  Result.AddPair('de', DateToISO8601(IncDay(LAte, -ADias)));
  Result.AddPair('ate', DateToISO8601(LAte));
end;

end.
