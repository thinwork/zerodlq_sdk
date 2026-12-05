// Usado pelos exemplos. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...

pub fn cliente() -> zerodlq::Result<zerodlq::ZeroDLQ> {
    let ler = |nome| std::env::var(nome).unwrap_or_default();
    zerodlq::ZeroDLQ::new(&ler("ZERODLQ_URL"), &ler("ZERODLQ_CHAVE"))
}

/// Período vindo da linha de comando (`de ate`, ISO 8601), com valores fictícios por padrão.
#[allow(dead_code)]
pub fn periodo() -> (String, String) {
    let mut args = std::env::args().skip(1);
    (
        args.next().unwrap_or_else(|| "2000-01-01T00:00:00Z".into()),
        args.next().unwrap_or_else(|| "2000-01-02T00:00:00Z".into()),
    )
}
