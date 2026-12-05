# ZeroDLQ para Delphi

SDK de **servidor** da API v1 do ZeroDLQ. Uma unit ([src/ZeroDLQ.pas](src/ZeroDLQ.pas)), só com a RTL (`System.Net.HttpClient`, `System.JSON`), sem componentes de terceiros e sem DLL do SDK. Para Win32 e Win64.

> **Este código ainda não foi compilado nem executado.** Foi escrito sem um compilador Delphi, e as assinaturas da RTL não foram conferidas na documentação oficial. Compile e rode os testes antes de usar.

> Não coloque a chave em programa instalado na máquina do usuário final: ela dá acesso aos dados do sistema.

## Requisitos

- Delphi 10.4 Sydney ou superior (a unit interrompe a compilação em versões anteriores). O mínimo vem de `THTTPClient.SendTimeout`; essa versão é a indicada por projetos de código aberto, não foi conferida na documentação da Embarcadero.

## Instalação

Copie `src/ZeroDLQ.pas` para o seu projeto, ou inclua a pasta `src` no caminho de busca. Mantenha também [LICENSE](LICENSE) e [NOTICE](NOTICE) na redistribuição.

Se preferir não incluir a unit, a alternativa é a DLL nativa x64 do SDK Rust deste repositório (`back/rust`, ainda em preparação e publicada separadamente). Ela não atende Win32.

## Começando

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

Entradas e respostas são `TJSONObject` / `TJSONArray` com os nomes do contrato (`openapi.yaml`). **O que você passa continua seu; o que o método devolve é seu e precisa de `Free`.**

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

Os valores de status estão em `TZeroDLQStatus`. Cada chamada cria o seu `THTTPClient`, sem estado compartilhado além da configuração.

## Paginação

```pascal
Filtros := TJSONObject.Create;
Filtros.AddPair('de', '2000-01-01T00:00:00Z');
Filtros.AddPair('ate', '2000-01-02T00:00:00Z');
Filtros.AddPair('status', TJSONArray.Create.Add(TZeroDLQStatus.Aberto));

Api.ConsultarTodas(Filtros,
  function(AFalha: TJSONObject): Boolean
  begin
    Writeln(AFalha.Values['guid'].Value);
    Result := True; // False para parar
  end);
```

O `AFalha` só vale durante a chamada. `de` e `ate` são obrigatórios, com janela de até 31 dias.

## Erros

```pascal
try
  Api.IncluirFalha(Falha).Free;
except
  on E: EZeroDLQ do
    // A API respondeu com erro (ou veio uma resposta inesperada, inclusive 3xx).
    Writeln(E.Status, ' ', E.Erro, ' ', E.Message, ' ', Length(E.Campos));
  on E: Exception do
    // Rede, TLS ou timeout: exceção nativa da RTL.
    Writeln(E.ClassName, ': ', E.Message);
end;
```

Argumento inválido (URL, chave, guid) levanta `EArgumentException`. Códigos e significados em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Erro da API como `EZeroDLQ`.
- Paginação por cursor.
- Tempo máximo: terceiro argumento do construtor, em milissegundos, padrão 10000. Ele é aplicado separadamente à conexão, ao envio e à espera da resposta (`ConnectionTimeout`, `SendTimeout`, `ResponseTimeout`): **não é um limite total** da chamada.

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

## Segurança de transporte

- Só `https://`; `http://` apenas para `localhost`, `127.0.0.1` e `[::1]`.
- `HandleRedirects := False`: a chave não é levada a outro endereço.
- O SDK não configura protocolo, cifra ou curva de TLS e não instala nenhum callback de validação de certificado. Vale o que a RTL e o sistema operacional fazem por padrão.
- A chave é recusada se não começar com `zdlq_` ou tiver espaço, quebra de linha, caractere de controle ou não ASCII, sem aparecer na mensagem. A classe não tem RTTI de campos, para a chave não sair em serializadores.
- Troca de chaves pós-quântica (por exemplo X25519MLKEM768): **não foi verificada** em nenhuma versão do Delphi ou do Windows.
- Proxy: o `THTTPClient` pode usar o proxy do sistema. O comportamento com `http://` local atrás de proxy não foi verificado; use `http://` só em desenvolvimento.

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios. Abra o `.dpr` no IDE, ou no **RAD Studio Command Prompt**:

```powershell
cd back\delphi\exemplos
```

```powershell
dcc32 -B IncluirFalha.dpr
```

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
```

```powershell
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
```

```powershell
.\IncluirFalha.exe
```

O RAD Studio Command Prompt padrão é o `cmd`: nele, use `set ZERODLQ_URL=...` e `set ZERODLQ_CHAVE=...`.

## Testes

[test/ZeroDLQTests.dpr](test/ZeroDLQTests.dpr) é um programa de console que sobe um servidor falso em `127.0.0.1:18765` com o Indy (incluído no RAD Studio; usado só nos testes) e exercita o `THTTPClient` de verdade. Nada sai da máquina.

No IDE:

1. **File > Open Project**, escolha `test\ZeroDLQTests.dpr`.
2. Escolha a plataforma (Windows 32-bit ou 64-bit) e use **Run > Run Without Debugging** (`Shift+Ctrl+F9`). Com o depurador, o IDE para em cada exceção que o teste provoca de propósito.
3. Se a janela fechar antes de você ler, compile (**Project > Build**) e execute o `.exe` gerado a partir de um terminal.

Pelo RAD Studio Command Prompt:

```powershell
cd back\delphi\test
```

```powershell
dcc32 -B ZeroDLQTests.dpr
```

```powershell
.\ZeroDLQTests.exe
```

Repita com `dcc64` para Win64. A última linha mostra quantas verificações passaram e falharam.

## Licença

Apache-2.0. Veja [LICENSE](LICENSE) e [NOTICE](NOTICE).
