// cargo run --example consultar_e_alterar -- <de> <ate>
// Atenção: muda para "reprocessado" a primeira falha aberta do período.
mod comum;

use zerodlq::{FiltrosConsulta, MudancaStatus, Status};

fn main() -> zerodlq::Result<()> {
    let api = comum::cliente()?;
    let (de, ate) = comum::periodo();
    let filtros = FiltrosConsulta {
        de,
        ate,
        status: vec![Status::Aberto],
        ..Default::default()
    };

    // consultar_todas percorre o cursor; consultar devolve uma página só.
    let Some(primeira) = api.consultar_todas(filtros).next().transpose()? else {
        println!("nenhuma falha aberta no período");
        return Ok(());
    };

    let detalhe = api.detalhe(&primeira.guid)?;
    println!("{}: {}", detalhe.falha.origem, detalhe.falha.erro_mensagem);

    let mudanca = MudancaStatus {
        status: Status::Reprocessado,
        motivo: "reenvio de exemplo".into(),
        usuario: None,
    };
    println!(
        "status agora: {:?}",
        api.alterar_status(&primeira.guid, &mudanca)?.status
    );
    Ok(())
}
