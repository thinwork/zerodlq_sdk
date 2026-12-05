// Incluir uma falha pela zerodlq.dll. Delphi XE2 ou superior, plataforma Win64.
// ATENÇÃO: este exemplo ainda NÃO foi compilado.
// A DLL é de 64 bits: um programa Win32 não consegue carregá-la.
program ExemploZeroDLQ;

{$APPTYPE CONSOLE}

uses
  System.SysUtils;

const
  Dll = 'zerodlq.dll';
  ZERODLQ_OK = 0;

type
  TZeroDLQCliente = Pointer;

function zerodlq_criar(config_json: PAnsiChar; out cliente: TZeroDLQCliente;
  out saida: PAnsiChar): Int32; cdecl; external Dll;
procedure zerodlq_destruir(cliente: TZeroDLQCliente); cdecl; external Dll;
procedure zerodlq_liberar(texto: PAnsiChar); cdecl; external Dll;
function zerodlq_incluir_falha(cliente: TZeroDLQCliente; falha_json: PAnsiChar;
  out saida: PAnsiChar): Int32; cdecl; external Dll;

// Copia o texto da DLL para uma string do Delphi e libera o original.
function Consumir(saida: PAnsiChar): string;
begin
  if saida = nil then
    Exit('');
  try
    Result := UTF8ToString(saida);
  finally
    zerodlq_liberar(saida);
  end;
end;

procedure Executar;
const
  Falha = '{"tipo_origem":"job","origem":"job-exemplo","id_origem":"execucao-000",' +
    '"mensagem":"linha 1","erro_mensagem":"exemplo"}';
var
  Cliente: TZeroDLQCliente;
  Saida: PAnsiChar;
  Codigo: Int32;
begin
  // O JSON traz a chave: leia de variável de ambiente ou cofre, nunca do código.
  Codigo := zerodlq_criar(PAnsiChar(UTF8Encode(GetEnvironmentVariable('ZERODLQ_CONFIG'))),
    Cliente, Saida);
  if Codigo <> ZERODLQ_OK then
    raise Exception.CreateFmt('ZeroDLQ %d: %s', [Codigo, Consumir(Saida)]);
  try
    Codigo := zerodlq_incluir_falha(Cliente, PAnsiChar(UTF8Encode(Falha)), Saida);
    Writeln(Codigo, ': ', Consumir(Saida));
  finally
    zerodlq_destruir(Cliente);
  end;
end;

begin
  try
    Executar;
  except
    on E: Exception do
    begin
      Writeln(E.Message);
      ExitCode := 1;
    end;
  end;
end.
