// Resumo do período: cargo run --example resumo -- <de> <ate>
mod comum;

use zerodlq::{CodigoErro, Erro, FiltrosResumo};

fn main() -> zerodlq::Result<()> {
    let api = comum::cliente()?;
    let (de, ate) = comum::periodo();
    let r = match api.resumo(&FiltrosResumo {
        de,
        ate,
        ..Default::default()
    }) {
        Err(Erro::Api(e)) if e.erro == CodigoErro::ConsultaPesada => {
            eprintln!("período grande demais: reduza a janela ou filtre um sistema");
            return Ok(());
        }
        r => r?,
    };
    println!(
        "{} falhas (antes: {}), baldes de {:?}",
        r.total, r.total_anterior, r.intervalo
    );
    for c in &r.por_classe {
        println!("{} {}", c.total, c.erro_classe);
    }
    match &r.abertas.calculado_em {
        None => println!("abertas: ainda não calculadas"),
        Some(em) => {
            println!(
                "abertas: {} ({} sem responsável), calculado em {em}",
                r.abertas.total, r.abertas.sem_responsavel
            );
            for f in &r.abertas.por_idade {
                println!("{} {} {}", f.faixa, f.s1, f.s2);
            }
        }
    }
    Ok(())
}
