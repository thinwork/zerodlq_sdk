// Batimento, sistemas e falhas agrupadas: cargo run --example acompanhar -- <de> <ate>
mod comum;

use zerodlq::FiltrosComuns;

fn main() -> zerodlq::Result<()> {
    let api = comum::cliente()?;
    api.batimento()?;

    for s in api.sistemas()? {
        println!(
            "{}: {}",
            s.sistema,
            s.ultimo_contato_em.as_deref().unwrap_or("sem contato")
        );
    }

    let (de, ate) = comum::periodo();
    for g in api.agrupadas(&FiltrosComuns {
        de,
        ate,
        ..Default::default()
    })? {
        println!(
            "{}x {}",
            g.total,
            g.exemplo_erro_mensagem.as_deref().unwrap_or("-")
        );
    }
    Ok(())
}
