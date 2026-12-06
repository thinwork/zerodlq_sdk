//! `zerodlq.dll`: interface C do cliente. O contrato está em `include/zerodlq.h`.
//!
//! Regras: textos em JSON UTF-8 terminados em NUL; o que a DLL devolve é liberado com
//! `zerodlq_liberar`; nenhum panic atravessa a fronteira; ponteiro nulo é recusado.

use std::ffi::{CStr, CString, c_char};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr;
use std::time::Duration;

use cliente::{
    Erro, FiltrosComuns, FiltrosConsulta, FiltrosResumo, MudancaStatus, NovaFalha, Pagina,
    TIMEOUT_PADRAO, ZeroDLQ,
};
use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};

pub const ZERODLQ_OK: i32 = 0;
pub const ZERODLQ_ERRO_API: i32 = 1;
pub const ZERODLQ_ERRO_ENTRADA: i32 = 2;
pub const ZERODLQ_ERRO_REDE: i32 = 3;
pub const ZERODLQ_ERRO_INTERNO: i32 = 4;

/// `consultar_todas` para de pedir páginas depois de juntar esta quantidade.
// shortcut: o resultado é montado inteiro em memória; para volumes maiores o chamador
// continua pelo proximo_cursor devolvido.
const MAXIMO_TODAS: usize = 10_000;

/// O que o ponteiro opaco `zerodlq_cliente` aponta.
pub struct Cliente(ZeroDLQ);

fn erro_json(status: u16, erro: &str, mensagem: &str) -> String {
    json!({"status": status, "erro": erro, "mensagem": mensagem, "campos": []}).to_string()
}

fn descrever(erro: &Erro) -> (i32, String) {
    match erro {
        Erro::Api(e) => (ZERODLQ_ERRO_API, json!(e).to_string()),
        Erro::Entrada(m) => (ZERODLQ_ERRO_ENTRADA, erro_json(0, "entrada", m)),
        Erro::Rede(_) => (ZERODLQ_ERRO_REDE, erro_json(0, "rede", &erro.to_string())),
    }
}

/// Fronteira comum: zera `saida`, captura panic e escreve o JSON de resposta ou de erro.
/// Sem `saida` nada é executado, para não incluir uma falha cuja resposta se perderia.
///
/// # Safety
/// `saida` é nulo ou aponta para um `char*` gravável.
unsafe fn executar(
    saida: *mut *mut c_char,
    f: impl FnOnce() -> Result<Option<String>, Erro>,
) -> i32 {
    if saida.is_null() {
        return ZERODLQ_ERRO_ENTRADA;
    }
    unsafe { *saida = ptr::null_mut() };
    catch_unwind(AssertUnwindSafe(|| {
        let (codigo, texto) = match f() {
            Ok(texto) => (ZERODLQ_OK, texto),
            Err(erro) => {
                let (codigo, texto) = descrever(&erro);
                (codigo, Some(texto))
            }
        };
        if let Some(texto) = texto {
            // JSON escapa o caractere nulo, então CString não falha.
            unsafe { *saida = CString::new(texto).map_or(ptr::null_mut(), CString::into_raw) };
        }
        codigo
    }))
    .unwrap_or_else(|_| {
        let texto = erro_json(0, "interno", "falha interna da biblioteca");
        unsafe { *saida = CString::new(texto).map_or(ptr::null_mut(), CString::into_raw) };
        ZERODLQ_ERRO_INTERNO
    })
}

/// # Safety
/// `p` é nulo ou um texto terminado em NUL, válido durante a chamada.
unsafe fn texto<'a>(p: *const c_char, nome: &str) -> Result<&'a str, Erro> {
    if p.is_null() {
        return Err(Erro::Entrada(format!("{nome} é nulo")));
    }
    unsafe { CStr::from_ptr(p) }
        .to_str()
        .map_err(|_| Erro::Entrada(format!("{nome} não é UTF-8")))
}

/// # Safety
/// Como em [`texto`].
unsafe fn entrada<T: DeserializeOwned>(p: *const c_char, nome: &str) -> Result<T, Erro> {
    serde_json::from_str(unsafe { texto(p, nome) }?)
        .map_err(|e| Erro::Entrada(format!("{nome}: {e}")))
}

/// # Safety
/// `p` é nulo ou veio de `zerodlq_criar` e ainda não foi destruído.
unsafe fn handle<'a>(p: *const Cliente) -> Result<&'a ZeroDLQ, Erro> {
    unsafe { p.as_ref() }
        .map(|c| &c.0)
        .ok_or_else(|| Erro::Entrada("cliente é nulo".into()))
}

fn responder(valor: impl Serialize) -> Result<Option<String>, Erro> {
    serde_json::to_string(&valor)
        .map(Some)
        .map_err(|e| Erro::Entrada(e.to_string()))
}

#[unsafe(no_mangle)]
pub extern "C" fn zerodlq_versao() -> *const c_char {
    concat!(env!("CARGO_PKG_VERSION"), "\0").as_ptr().cast()
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_criar(
    config_json: *const c_char,
    cliente: *mut *mut Cliente,
    saida: *mut *mut c_char,
) -> i32 {
    #[derive(Deserialize)]
    #[serde(deny_unknown_fields)]
    struct Config {
        url: String,
        chave: String,
        timeout_ms: Option<u64>,
    }
    if !cliente.is_null() {
        unsafe { *cliente = ptr::null_mut() };
    }
    unsafe {
        executar(saida, || {
            if cliente.is_null() {
                return Err(Erro::Entrada("cliente é nulo".into()));
            }
            // A mensagem do serde pode repetir valores, e aqui um deles é a chave.
            let config: Config = serde_json::from_str(texto(config_json, "config_json")?).map_err(|_| {
                Erro::Entrada(r#"config_json inválido: use {"url":"https://...","chave":"zdlq_...","timeout_ms":10000}"#.into())
            })?;
            let timeout = match config.timeout_ms {
                Some(0) => return Err(Erro::Entrada("timeout_ms deve ser maior que zero".into())),
                Some(ms) => Duration::from_millis(ms),
                None => TIMEOUT_PADRAO,
            };
            let novo = ZeroDLQ::com_timeout(&config.url, &config.chave, timeout)?;
            *cliente = Box::into_raw(Box::new(Cliente(novo)));
            Ok(None)
        })
    }
}

/// # Safety
/// `cliente` é nulo ou veio de `zerodlq_criar`, não foi destruído e não está em uso.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_destruir(cliente: *mut Cliente) {
    if !cliente.is_null() {
        let _ = catch_unwind(AssertUnwindSafe(|| drop(unsafe { Box::from_raw(cliente) })));
    }
}

/// # Safety
/// `texto` é nulo ou foi devolvido por esta DLL e ainda não foi liberado.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_liberar(texto: *mut c_char) {
    if !texto.is_null() {
        let _ = catch_unwind(AssertUnwindSafe(|| {
            drop(unsafe { CString::from_raw(texto) })
        }));
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_incluir_falha(
    cliente: *const Cliente,
    falha_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let falha: NovaFalha = entrada(falha_json, "falha_json")?;
            responder(api.incluir_falha(&falha)?)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_alterar_status(
    cliente: *const Cliente,
    guid: *const c_char,
    mudanca_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let mudanca: MudancaStatus = entrada(mudanca_json, "mudanca_json")?;
            responder(api.alterar_status(texto(guid, "guid")?, &mudanca)?)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_consultar(
    cliente: *const Cliente,
    filtros_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let filtros: FiltrosConsulta = entrada(filtros_json, "filtros_json")?;
            responder(api.consultar(&filtros)?)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_consultar_todas(
    cliente: *const Cliente,
    filtros_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let mut filtros: FiltrosConsulta = entrada(filtros_json, "filtros_json")?;
            let mut itens = Vec::new();
            loop {
                let pagina = api.consultar(&filtros)?;
                itens.extend(pagina.itens);
                match pagina.proximo_cursor.filter(|c| !c.is_empty()) {
                    Some(cursor) if itens.len() < MAXIMO_TODAS => filtros.cursor = Some(cursor),
                    proximo_cursor => {
                        return responder(Pagina {
                            itens,
                            proximo_cursor,
                        });
                    }
                }
            }
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_detalhe(
    cliente: *const Cliente,
    guid: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            responder(handle(cliente)?.detalhe(texto(guid, "guid")?)?)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_agrupadas(
    cliente: *const Cliente,
    filtros_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let filtros: FiltrosComuns = entrada(filtros_json, "filtros_json")?;
            let grupos: Value = json!(api.agrupadas(&filtros)?);
            responder(json!({ "grupos": grupos }))
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_resumo(
    cliente: *const Cliente,
    filtros_json: *const c_char,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            let api = handle(cliente)?;
            let filtros: FiltrosResumo = entrada(filtros_json, "filtros_json")?;
            responder(api.resumo(&filtros)?)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_batimento(
    cliente: *const Cliente,
    saida: *mut *mut c_char,
) -> i32 {
    unsafe {
        executar(saida, || {
            handle(cliente)?.batimento()?;
            Ok(None)
        })
    }
}

/// # Safety
/// Ver `include/zerodlq.h`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn zerodlq_sistemas(cliente: *const Cliente, saida: *mut *mut c_char) -> i32 {
    unsafe {
        executar(saida, || {
            responder(json!({ "sistemas": handle(cliente)?.sistemas()? }))
        })
    }
}

#[cfg(test)]
mod testes {
    use super::*;

    fn ler(saida: *mut c_char) -> Value {
        let valor =
            serde_json::from_str(unsafe { CStr::from_ptr(saida) }.to_str().unwrap()).unwrap();
        unsafe { zerodlq_liberar(saida) };
        valor
    }

    #[test]
    fn panic_nao_atravessa_a_fronteira() {
        let mut saida = ptr::null_mut();
        let codigo = unsafe { executar(&mut saida, || panic!("proposital")) };
        assert_eq!(codigo, ZERODLQ_ERRO_INTERNO);
        assert_eq!(ler(saida)["erro"], "interno");
    }

    #[test]
    fn ponteiros_nulos_sao_recusados() {
        let mut saida = ptr::null_mut();
        unsafe {
            assert_eq!(
                zerodlq_batimento(ptr::null(), &mut saida),
                ZERODLQ_ERRO_ENTRADA
            );
            assert_eq!(ler(saida)["erro"], "entrada");
            assert_eq!(
                zerodlq_batimento(ptr::null(), ptr::null_mut()),
                ZERODLQ_ERRO_ENTRADA
            );
            assert_eq!(
                zerodlq_criar(ptr::null(), ptr::null_mut(), &mut saida),
                ZERODLQ_ERRO_ENTRADA
            );
            zerodlq_liberar(saida);
            zerodlq_liberar(ptr::null_mut());
            zerodlq_destruir(ptr::null_mut());
        }
    }

    #[test]
    fn config_invalida_nao_repete_a_chave() {
        let config = c"{\"url\":\"https://zerodlq.exemplo.invalid\",\"chave\":\"zdlq_xxxxxxxx\",\"timeout_ms\":\"x\"}";
        let (mut cliente, mut saida) = (ptr::null_mut(), ptr::null_mut());
        let codigo = unsafe { zerodlq_criar(config.as_ptr(), &mut cliente, &mut saida) };
        assert_eq!(codigo, ZERODLQ_ERRO_ENTRADA);
        assert!(cliente.is_null());
        assert!(!ler(saida).to_string().contains("zdlq_xxxxxxxx"));
    }
}
