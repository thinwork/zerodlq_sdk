# ZeroDLQ para Rust, e `zerodlq.dll` para outras linguagens

SDK de **servidor** da API v1 do ZeroDLQ (registro de falhas de integração, DLQ).

> A chave dá acesso aos dados do sistema: não a distribua dentro de programa que vá para a máquina de usuário final.

| Pasta | O que é |
|---|---|
| `src/` | Crate `zerodlq`: cliente síncrono em Rust. |
| `ffi/` | Gera `zerodlq.dll` (Windows x64) com interface C. |
| `include/zerodlq.h` | Cabeçalho C, com as regras de memória e de threads. |
| `exemplos/`, `ffi/exemplos/` | Rust; C e Delphi. |

Testado com Rust 1.100.1; versões anteriores não foram verificadas. No Windows são necessárias as Build Tools do Visual Studio com a carga "Desenvolvimento para desktop com C++" **incluindo o Windows SDK**.

## Instalação (Rust)

A crate ainda não está no crates.io. Use pelo repositório:

```toml
[dependencies]
zerodlq = { git = "https://github.com/thinwrok/zerodlq_sdk" }
```

## Começando

```rust
use zerodlq::{NovaFalha, TipoOrigem, ZeroDLQ};

let api = ZeroDLQ::new(&std::env::var("ZERODLQ_URL")?, &std::env::var("ZERODLQ_CHAVE")?)?;

let mut falha = NovaFalha::new(TipoOrigem::Job, "job-exemplo", "linha 1", "registro não encontrado");
falha.id_origem = Some("execucao-000".into());
let incluida = api.incluir_falha(&falha)?;
```

Os nomes dos campos são os mesmos do contrato (`openapi.yaml`). Datas são texto ISO 8601 com fuso. Use no máximo microssegundos na fração de segundo: se a sua biblioteca de datas gera nanossegundos, reduza (isso vale também para o JSON passado à DLL).

| Método | Faz |
|---|---|
| `incluir_falha(&falha)` | Registra uma falha. |
| `alterar_status(guid, &mudanca)` | Altera somente o status. |
| `consultar(&filtros)` | Uma página do período. |
| `consultar_todas(filtros)` | Iterador por todas as páginas. |
| `detalhe(guid)` | Payload, headers, stack trace e histórico. |
| `agrupadas(&filtros)` | Causas que mais se repetem. |
| `resumo(&filtros)` | Totais, série do período e situação das falhas abertas (painel). |
| `batimento()` | Avisa que o processo está vivo. |
| `sistemas()` | Último contato de cada sistema. |

`resumo(&FiltrosResumo { de, ate, tipo_origem, sistema })`: `de` e `ate` são obrigatórios; esta rota não tem `status` nem `limite`. `intervalo` (`Minuto`, `Hora` ou `Dia`) vem da janela pedida, e `de`/`ate` da resposta são a janela efetiva, que pode ser maior que a pedida. `abertas` mostra a situação atual e ignora o período; `abertas.calculado_em` é `None` até o primeiro cálculo. Período grande pode voltar 503 com `CodigoErro::ConsultaPesada` (`"consulta_pesada"` na DLL): reduza a janela ou filtre um sistema; repetir a mesma chamada não ajuda. Na DLL, `zerodlq_resumo(cliente, filtros_json, &saida)`.

```rust
match api.resumo(&FiltrosResumo { de, ate, ..Default::default() }) {
    Ok(r) => println!("{} falhas, abertas: {}", r.total, r.abertas.total),
    Err(Erro::Api(e)) if e.erro == CodigoErro::ConsultaPesada => eprintln!("reduza a janela"),
    Err(e) => eprintln!("{e}"),
}
```

O cliente é síncrono. Dentro de um runtime assíncrono, chame-o numa thread própria para bloqueio (por exemplo `spawn_blocking`).

## Erros

```rust
use zerodlq::Erro;

match api.incluir_falha(&falha) {
    Ok(incluida) => println!("{}", incluida.guid),
    Err(Erro::Api(e)) => eprintln!("{} {:?} {} {:?}", e.status, e.erro, e.mensagem, e.campos),
    Err(Erro::Rede(e)) => eprintln!("rede, TLS ou timeout: {e}"),
    Err(Erro::Entrada(m)) => eprintln!("argumento recusado: {m}"),
}
```

Códigos e significados em [docs/erros.md](../../docs/erros.md).

O SDK **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros. O timeout padrão é de 10 s (`ZeroDLQ::com_timeout` para mudar). Redirecionamento não é seguido.

Proxy: as variáveis de ambiente usuais (`HTTPS_PROXY`, `NO_PROXY`) valem, exceto para endereços da própria máquina.

## Exemplos

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
cargo run --example incluir_falha
```

Outros: `consultar_e_alterar`, `acompanhar`, `resumo`, `capturar_no_job`.

## `zerodlq.dll`

```powershell
cargo build --release --workspace
```

Saem `target\release\zerodlq.dll` e, no alvo `msvc`, a biblioteca de importação `zerodlq.dll.lib`. O runtime C é ligado estaticamente (`.cargo/config.toml`): a DLL não pede o Visual C++ Redistributable. Não há binário publicado: gere o seu.

- Entrada e saída em JSON UTF-8; o que a DLL devolve é liberado com `zerodlq_liberar`.
- Regras completas, códigos de retorno e threads em [include/zerodlq.h](include/zerodlq.h).
- Exemplo em C: [ffi/exemplos/exemplo.c](ffi/exemplos/exemplo.c). Compilado e executado com `cl` (Windows x64) e com GCC (Linux).
- Exemplo em Delphi (**ainda não compilado**): [ffi/exemplos/ExemploZeroDLQ.dpr](ffi/exemplos/ExemploZeroDLQ.dpr).

A DLL é **somente de 64 bits**. Processo de 32 bits não a carrega, e isso inclui o Visual Basic 6, o Delphi Win32 e o Office de 32 bits. VB.NET (processo x64) e VBA 64 bits podem declará-la; lembre que as strings dessas linguagens são UTF-16 e precisam ser convertidas para UTF-8 nos dois sentidos. Nenhum exemplo em VB foi escrito nem testado.

## Segurança de transporte

O TLS é o do [rustls](https://github.com/rustls/rustls), com o provedor criptográfico aws-lc-rs; os certificados são validados pelo repositório do sistema operacional. Não há opção para desligar a validação, e o SDK não fixa curvas, cifras nem versão de TLS. Se a sua aplicação instalar outro `CryptoProvider` como padrão do processo, é ele que vale.

Com o provedor padrão e o recurso `prefer-post-quantum` do rustls (ligado no `Cargo.toml`), o teste `client_hello_oferece_x25519mlkem768` confere que o cliente oferece o grupo híbrido X25519MLKEM768 como primeira opção. O que o teste verifica é a oferta: a troca só acontece se o servidor também oferecer o grupo, e nenhum handshake com servidor real foi testado. Verificado com rustls 0.23.48 e aws-lc-rs 1.19.0 (versões do `Cargo.lock`), em Linux x86_64 e em Windows x64 (alvos `msvc` e `gnu`).

## Desenvolvimento

```powershell
cargo test --workspace
```

```powershell
cargo build --release --workspace
```

```powershell
python ffi/testes/testar_dll.py
```

Os testes não usam rede externa: sobem um servidor falso em `127.0.0.1`.

**Estado (Rust 1.100.1):**

| Alvo | Testes | Build release | Chamada de fora |
|---|---|---|---|
| Linux x86_64 | passaram | passou | `libzerodlq.so` por ctypes e pelo exemplo em C |
| Windows x64, `x86_64-pc-windows-gnu` (compilado no Linux, executado no Windows) | passaram | passou | `zerodlq.dll` por ctypes |
| Windows x64, `x86_64-pc-windows-msvc` | passaram | passou | `zerodlq.dll` por ctypes e pelo exemplo em C |

O CI repete as linhas Linux e `msvc` (testes, clippy, build e as duas chamadas de fora). O alvo `gnu` não está no CI.

Contra uma instância de teste da API (Linux x86_64, HTTP local), passaram as oito operações pelo crate e pela `libzerodlq.so`. A `zerodlq.dll` no Windows não foi testada contra a API, nem HTTPS contra um servidor real.

Licença: Apache-2.0.
