# ZeroDLQ para Delphi, Free Pascal e Lazarus

SDK de **servidor** da API v1 do ZeroDLQ. Uma unit só ([src/ZeroDLQ.pas](src/ZeroDLQ.pas)), sem componentes de terceiros e sem DLL do SDK.

> ⚠️ **O caminho do Delphi NÃO foi compilado nem executado.** Os testes abaixo foram feitos só com Free Pascal e Lazarus, que usam outro trecho da unit (outro transporte HTTP e outra biblioteca JSON). No Delphi, compile e rode os testes antes de usar.

> Não coloque a chave em programa instalado na máquina do usuário final: ela dá acesso aos dados do sistema.

## O que foi testado

| Ambiente | Situação |
|---|---|
| Free Pascal 3.2.2, Win64 | Unit, testes e exemplos compilados; testes passando. |
| Lazarus 4.8 (`lazbuild`), Win64, modo UTF-8 | Testes passando. Nenhuma aplicação com tela (LCL) foi testada. |
| CI: FPC 3.2.2 do Lazarus 4.0, Win64 | Testes com `fpc` e com `lazbuild` passando; exemplos compilados. |
| Free Pascal / Lazarus em Win32 | Não testado. |
| Free Pascal / Lazarus em Linux ou macOS | Não suportado: a unit interrompe a compilação. |
| Delphi 10.4+, Win32 e Win64 | **Não compilado nem testado.** |

Os testes usam um servidor falso local. Nada foi testado contra uma instalação real do ZeroDLQ.

| | Delphi | Free Pascal e Lazarus |
|---|---|---|
| HTTP | `THTTPClient` (`System.Net.HttpClient`) | WinHTTP |
| JSON | `System.JSON` | `fpjson` |
| Erro de rede, TLS ou timeout | exceção nativa da RTL | `EZeroDLQTransporte` |
| Callback de `ConsultarTodas` | método anônimo | função, que pode ser aninhada |

Se preferir não incluir a unit, a alternativa é a DLL nativa x64 do SDK Rust deste repositório (`back/rust`, publicada separadamente). Ela não atende Win32.

## Delphi

Requer 10.4 Sydney ou superior (a unit interrompe a compilação em versões anteriores). O mínimo vem de `THTTPClient.SendTimeout`; a versão é a indicada por projetos de código aberto. Ela e as demais assinaturas da RTL **não foram conferidas** na documentação da Embarcadero.

Copie `src/ZeroDLQ.pas` para o projeto, ou inclua a pasta `src` no caminho de busca.

```pascal
uses
  System.SysUtils, System.JSON, ZeroDLQ;

var
  Api: TZeroDLQ;
  Falha, Resposta: TJSONObject;
begin
  Api := TZeroDLQ.Create(
    GetEnvironmentVariable('ZERODLQ_URL'),    // https://zerodlq.exemplo.invalid
    GetEnvironmentVariable('ZERODLQ_CHAVE')); // zdlq_xxxxxxxx...
  Falha := TJSONObject.Create;
  try
    Falha.AddPair('tipo_origem', 'job');
    Falha.AddPair('origem', 'job-exemplo');
    Falha.AddPair('id_origem', 'execucao-000');
    Falha.AddPair('mensagem', 'linha 1');
    Falha.AddPair('erro_mensagem', 'registro não encontrado');

    Resposta := Api.IncluirFalha(Falha);
    try
      Writeln(Resposta.Values['guid'].Value);
    finally
      Resposta.Free;
    end;
  finally
    Falha.Free;
    Api.Free;
  end;
end.
```

Paginação:

```pascal
Api.ConsultarTodas(Filtros,
  function(AFalha: TJSONObject): Boolean
  begin
    Writeln(AFalha.Values['guid'].Value);
    Result := True; // False para parar
  end);
```

Exemplos: os arquivos `.dpr` em [exemplos/](exemplos/). Abra no IDE ou use `dcc32 -B IncluirFalha.dpr` no RAD Studio Command Prompt.

Testes: abra `test\ZeroDLQTests.dpr`, escolha a plataforma e use **Run > Run Without Debugging** (`Shift+Ctrl+F9`); com o depurador, o IDE para em cada exceção que o teste provoca de propósito. Se a janela fechar antes de você ler, compile (**Project > Build**) e execute o `.exe` em um terminal. Pelo RAD Studio Command Prompt, na pasta `back\delphi\test`:

```powershell
dcc32 -B ZeroDLQTests.dpr
```

```powershell
.\ZeroDLQTests.exe
```

Repita com `dcc64` para Win64. O servidor falso destes testes usa o Indy, incluído no RAD Studio.

## Free Pascal

Testado com o 3.2.2 para Win64. Só Windows. Inclua a pasta `src` no caminho de units (`-Fu`).

```pascal
program Exemplo;

{$MODE DELPHI}{$H+}
{$CODEPAGE UTF8}

uses
  SysUtils, fpjson, ZeroDLQ;

var
  Api: TZeroDLQ;
  Falha, Resposta: TJSONObject;
begin
  SetMultiByteConversionCodePage(CP_UTF8); // textos em UTF-8, como no Lazarus
  Api := TZeroDLQ.Create(
    GetEnvironmentVariable('ZERODLQ_URL'),    // https://zerodlq.exemplo.invalid
    GetEnvironmentVariable('ZERODLQ_CHAVE')); // zdlq_xxxxxxxx...
  Falha := TJSONObject.Create;
  try
    Falha.Add('tipo_origem', 'job');
    Falha.Add('origem', 'job-exemplo');
    Falha.Add('id_origem', 'execucao-000');
    Falha.Add('mensagem', 'linha 1');
    Falha.Add('erro_mensagem', 'registro não encontrado');

    Resposta := Api.IncluirFalha(Falha);
    try
      Writeln(Resposta.Strings['guid']);
    finally
      Resposta.Free;
    end;
  finally
    Falha.Free;
    Api.Free;
  end;
end.
```

Paginação, com `{$MODESWITCH NESTEDPROCVARS}` no programa que usa uma função aninhada:

```pascal
procedure Listar(Api: TZeroDLQ; Filtros: TJSONObject);

  function Mostrar(AFalha: TJSONObject): Boolean;
  begin
    Writeln(AFalha.Strings['guid']);
    Result := True; // False para parar
  end;

begin
  Api.ConsultarTodas(Filtros, Mostrar);
end;
```

Exemplos: [exemplos/ExemplosFPC.lpr](exemplos/ExemplosFPC.lpr) reúne todos em um programa. Na pasta `back\delphi\exemplos`:

```powershell
fpc ExemplosFPC.lpr
```

```powershell
.\ExemplosFPC.exe sistemas
```

Testes, na pasta `back\delphi\test`:

```powershell
fpc ZeroDLQTestsFPC.lpr
```

```powershell
.\ZeroDLQTestsFPC.exe
```

O servidor falso usa só a FCL e escuta em `127.0.0.1:18791`.

## Lazarus

A unit é a mesma do Free Pascal. Em **Project > Project Options > Compiler Options > Paths > Other unit files**, inclua a pasta `src`. O código é o da seção anterior, sem `{$CODEPAGE}` e sem `SetMultiByteConversionCodePage`: a aplicação Lazarus já trabalha em UTF-8.

As chamadas esperam a resposta; em aplicação com tela, faça-as fora da thread da interface.

Testes, na pasta `back\delphi\test` (ou abra o `.lpi` no IDE):

```powershell
lazbuild ZeroDLQTestsFPC.lpi
```

```powershell
.\lib\ZeroDLQTestsLaz.exe
```

## Operações

| Método | Faz |
|---|---|
| `IncluirFalha(Falha)` | Registra uma falha. |
| `AlterarStatus(Guid, Mudanca)` | Altera somente o status. |
| `Consultar(Filtros)` | Uma página do período. |
| `ConsultarTodas(Filtros, Acao)` | Percorre todas as páginas. |
| `Detalhe(Guid)` | Payload, headers, stack trace e histórico. |
| `Agrupadas(Filtros)` | Causas que mais se repetem. |
| `Batimento` | Avisa que o processo está vivo. |
| `Sistemas` | Último contato de cada sistema. |
| `Resumo(Filtros)` | Totais e série de chegadas do período, mais a situação atual das falhas abertas. |

Entradas e respostas são `TJSONObject` / `TJSONArray` com os nomes do contrato (`openapi.yaml`). **O que você passa continua seu; o que o método devolve é seu e precisa de `Free`.** O item recebido no `ConsultarTodas` só vale durante a chamada. Os valores de status estão em `TZeroDLQStatus`. `de` e `ate` são obrigatórios nas consultas, com janela de até 31 dias.

### Resumo

`Resumo` devolve um `TZeroDLQResumo` (record, sem `Free`) com os campos de `GET /v1/resumo` na grafia do Pascal: `Intervalo` (`minuto`, `hora` ou `dia`), `De`, `Ate`, `Serie`, `Total`, `TotalAnterior`, `PorSistema`, `PorClasse`, `PorTipo` e `Abertas` (`CalculadoEm`, `Total`, `SemResponsavel`, `PorIdade`). Datas são o texto ISO 8601 da API. `Abertas.CalculadoEm` vem vazio até a API fazer o primeiro cálculo.

Os filtros continuam um `TJSONObject`: `de` e `ate` são obrigatórios; `sistema` e `tipo_origem` são opcionais. Qualquer outro nome (`status`, `limite`, `cursor`...) levanta `EArgumentException` antes de enviar, porque a rota não os aceita. Use para `de` e `ate` o mesmo formato das consultas (ISO 8601 com no máximo milissegundos; a API recusa 8 ou mais casas na fração de segundo). Janela pedida acima de 1 h: a API arredonda para horas cheias UTC e devolve a janela efetiva em `De` e `Ate`.

Para um período grande demais a API responde 503 com `consulta_pesada`: sai como `EZeroDLQ` com `Status = 503` e `Erro = 'consulta_pesada'`. O SDK não repete; peça uma janela menor.

Exemplos: [exemplos/Resumo.dpr](exemplos/Resumo.dpr) (Delphi) e o comando `resumo` de [exemplos/ExemplosFPC.lpr](exemplos/ExemplosFPC.lpr).

Cada chamada abre a sua própria sessão HTTP, sem estado compartilhado além da configuração. A conexão não é reaproveitada.

## Erros

- `EZeroDLQ`: a API respondeu com erro, ou veio uma resposta inesperada (inclusive 3xx). Traz `Status`, `Erro`, `Message` e `Campos`.
- `EZeroDLQTransporte` (Free Pascal e Lazarus): rede, TLS ou timeout. `Codigo` é o erro do WinHTTP: 12002 é tempo esgotado e 12175 é falha de TLS, como certificado inválido. No Delphi sai a exceção nativa da RTL.
- `EArgumentException`: URL, chave ou guid inválido.

Códigos e significados da API em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Erro da API como `EZeroDLQ`.
- Paginação por cursor.
- Tempo máximo: terceiro argumento do construtor, em milissegundos, padrão 10000. Vale por etapa (conexão, envio, espera da resposta): **não é um limite total**. No WinHTTP ele também **não é preciso**: nos testes (Windows 11, Free Pascal), a espera da resposta estourou em degraus de cerca de 4 s (limite de 300 ms em 4 s, 5 s em 8 s, 10 s em 12 s).

O SDK **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

## Segurança de transporte

- Só `https://`; `http://` apenas para `localhost`, `127.0.0.1` e `[::1]`.
- Redirecionamento não é seguido, para a chave não ir a outro endereço.
- O SDK não configura protocolo, cifra ou curva de TLS e não altera a validação do certificado. Não há opção para desligá-la. Também não liga a conferência de revogação.
- A chave é recusada se não começar com `zdlq_` ou tiver espaço, quebra de linha, caractere de controle ou não ASCII, sem aparecer na mensagem.
- Troca de chaves pós-quântica (por exemplo X25519MLKEM768): **não foi verificada** em nenhum compilador nem versão do Windows.

**Free Pascal e Lazarus.** O transporte é o WinHTTP, que usa o TLS e os certificados do Windows e não precisa de DLL do OpenSSL. O `TFPHTTPClient` não foi usado porque, no código-fonte do FPC 3.2.2, ele não oferece opção de verificar o certificado e o suporte a OpenSSL vem com a verificação desligada. Verificado em Windows 11: um certificado autoassinado em servidor local foi recusado (erro 12175) sem que a requisição HTTP chegasse ao servidor; certificados vencido, de outro nome e de raiz não confiável, de um site público de teste, também foram recusados com 12175; um certificado válido foi aceito. Os casos públicos foram conferidos à mão, com chave fictícia, e não fazem parte dos testes. Em `http://` local o proxy é ignorado; em `https://` vale o proxy do WinHTTP (`netsh winhttp`), não o das opções de Internet.

**Delphi.** `HandleRedirects := False` e nenhum callback de certificado. Nada disso foi executado. O `THTTPClient` pode usar o proxy do sistema; o comportamento com `http://` local atrás de proxy não foi verificado, então use `http://` só em desenvolvimento.

### Repetir o teste de certificado inválido

Os testes têm um caso opcional, ligado pela variável `ZERODLQ_TESTE_TLS_URL`. Em uma pasta temporária, **fora do repositório**, com o OpenSSL (vem com o Git para Windows, no Git Bash):

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout chave.pem -out cert.pem -days 1 -subj "//CN=localhost" -addext "subjectAltName=DNS:localhost,IP:127.0.0.1"
openssl s_server -accept 18443 -cert cert.pem -key chave.pem -www
```

Em outro terminal:

```powershell
$env:ZERODLQ_TESTE_TLS_URL = "https://localhost:18443"
```

Rode os testes de novo. No Free Pascal e no Lazarus, a saída deve trazer `certificado inválido recusado` com o erro 12175. No Delphi, confira na mensagem que o motivo da recusa é o certificado.

## Licença

Apache-2.0. Veja [LICENSE](LICENSE) e [NOTICE](NOTICE). Mantenha os dois na redistribuição.
