mod comum;

use zerodlq::{NovaFalha, TipoOrigem};

fn main() -> zerodlq::Result<()> {
    let mut falha = NovaFalha::new(
        TipoOrigem::Kafka,
        "pedidos.exemplo",
        r#"{"pedido":0}"#,
        "registro não encontrado",
    );
    falha.grupo = Some("grupo-exemplo".into());
    falha.particao = Some(0);
    falha.offset_origem = Some(0);

    let incluida = comum::cliente()?.incluir_falha(&falha)?;
    println!("{} em {}", incluida.guid, incluida.registrado_em);
    Ok(())
}
