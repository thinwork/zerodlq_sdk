// Capturar a falha de um job sem perder o erro original se o registro também falhar.
mod comum;

use std::error::Error;
use zerodlq::{NovaFalha, TipoOrigem};

fn processar_linha(linha: &str) -> Result<(), Box<dyn Error>> {
    Err(format!("registro não encontrado na linha {linha}").into())
}

fn main() -> Result<(), Box<dyn Error>> {
    let linha = "1";
    let Err(original) = processar_linha(linha) else {
        return Ok(());
    };

    let mut falha = NovaFalha::new(
        TipoOrigem::Job,
        "job-exemplo",
        format!("linha {linha}"),
        original.to_string(),
    );
    falha.id_origem = Some("execucao-000".into());
    if let Err(no_registro) = comum::cliente().and_then(|api| api.incluir_falha(&falha)) {
        // Guarde a falha onde você já guarda hoje. Não repita a inclusão às cegas:
        // se a primeira chegou, nasce um registro duplicado.
        eprintln!("não foi possível registrar no ZeroDLQ: {no_registro}");
    }
    Err(original) // o job continua falhando, com o erro original
}
