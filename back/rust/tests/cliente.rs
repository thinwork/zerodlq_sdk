//! Testes sem rede externa: um servidor falso em 127.0.0.1 devolve respostas prontas.

use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::mpsc::{Receiver, channel};
use std::thread;
use std::time::Duration;

use serde_json::{Value, json};
use zerodlq::*;

const CHAVE: &str = "zdlq_xxxxxxxx";
const GUID: &str = "00000000-0000-0000-0000-000000000000";
const DE: &str = "2000-01-01T00:00:00Z";
const ATE: &str = "2000-01-02T00:00:00Z";

struct Pedido {
    linha: String,
    cabecalhos: String,
    corpo: String,
}

fn ler(conexao: &mut TcpStream) -> Pedido {
    let mut dados = Vec::new();
    let mut pedaco = [0; 4096];
    loop {
        let n = conexao.read(&mut pedaco).unwrap();
        assert!(n > 0, "conexão fechada antes do fim do pedido");
        dados.extend_from_slice(&pedaco[..n]);
        let texto = String::from_utf8_lossy(&dados).into_owned();
        let Some((topo, corpo)) = texto.split_once("\r\n\r\n") else {
            continue;
        };
        let (linha, cabecalhos) = topo.split_once("\r\n").unwrap_or((topo, ""));
        let cabecalhos = cabecalhos.to_ascii_lowercase();
        let tamanho = cabecalhos
            .lines()
            .find_map(|l| l.strip_prefix("content-length:"))
            .map_or(0, |v| v.trim().parse().unwrap());
        if corpo.len() >= tamanho {
            return Pedido {
                linha: linha.into(),
                cabecalhos,
                corpo: corpo.into(),
            };
        }
    }
}

/// Sobe o servidor com uma resposta por requisição, na ordem.
fn servidor(respostas: Vec<(u16, String)>) -> (String, Receiver<Pedido>) {
    let escuta = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("http://{}", escuta.local_addr().unwrap());
    let (envia, recebe) = channel();
    thread::spawn(move || {
        for (status, corpo) in respostas {
            let (mut conexao, _) = escuta.accept().unwrap();
            envia.send(ler(&mut conexao)).unwrap();
            write!(
                conexao,
                "HTTP/1.1 {status} X\r\nConnection: close\r\nLocation: /outro\r\nContent-Length: {}\r\n\r\n{corpo}",
                corpo.len()
            )
            .unwrap();
        }
    });
    (url, recebe)
}

fn cliente(respostas: Vec<(u16, Value)>) -> (ZeroDLQ, Receiver<Pedido>) {
    let respostas = respostas
        .into_iter()
        .map(|(s, v)| {
            (
                s,
                if v.is_null() {
                    String::new()
                } else {
                    v.to_string()
                },
            )
        })
        .collect();
    let (url, pedidos) = servidor(respostas);
    (ZeroDLQ::new(&format!("{url}/"), CHAVE).unwrap(), pedidos)
}

fn falha_json(guid: &str) -> Value {
    json!({
        "guid": guid, "registrado_em": DE, "sistema": "sistema-exemplo", "tipo_origem": "job",
        "origem": "job-exemplo", "grupo": null, "particao": null, "offset_origem": null,
        "id_origem": "execucao-000", "erro_classe": null, "erro_mensagem": "exemplo",
        "tentativas": null, "ocorrido_em": null, "correlation_id": null, "responsavel": null,
        "assinatura": "00", "status": 1
    })
}

fn periodo() -> FiltrosConsulta {
    FiltrosConsulta {
        de: DE.into(),
        ate: ATE.into(),
        ..Default::default()
    }
}

#[test]
fn incluir_falha_envia_post_autenticado_sem_campos_vazios() {
    let (api, pedidos) = cliente(vec![(
        201,
        json!({"guid": GUID, "registrado_em": DE, "status": 1}),
    )]);
    let mut falha = NovaFalha::new(TipoOrigem::Job, "job-exemplo", "linha 1", "exemplo");
    falha.id_origem = Some("execucao-000".into());

    let r = api.incluir_falha(&falha).unwrap();

    assert_eq!(r.guid, GUID);
    assert_eq!(r.status, Status::Aberto);
    let p = pedidos.recv().unwrap();
    assert_eq!(p.linha, "POST /v1/mensagens HTTP/1.1");
    assert!(p.cabecalhos.contains("authorization: bearer zdlq_xxxxxxxx"));
    assert!(p.cabecalhos.contains("content-type: application/json"));
    assert_eq!(
        serde_json::from_str::<Value>(&p.corpo).unwrap(),
        json!({"tipo_origem": "job", "origem": "job-exemplo", "mensagem": "linha 1",
               "erro_mensagem": "exemplo", "id_origem": "execucao-000"})
    );
}

#[test]
fn alterar_status_envia_patch_com_o_numero_do_status() {
    let resposta = json!({"guid": GUID, "status_anterior": 1, "status": 3, "alterado_em": DE});
    let (api, pedidos) = cliente(vec![(200, resposta)]);
    let mudanca = MudancaStatus {
        status: Status::Fechado,
        motivo: "exemplo".into(),
        usuario: None,
    };

    assert_eq!(
        api.alterar_status(GUID, &mudanca).unwrap().status,
        Status::Fechado
    );

    let p = pedidos.recv().unwrap();
    assert_eq!(
        p.linha,
        format!("PATCH /v1/mensagens/{GUID}/status HTTP/1.1")
    );
    assert_eq!(
        serde_json::from_str::<Value>(&p.corpo).unwrap(),
        json!({"status": 3, "motivo": "exemplo"})
    );
}

#[test]
fn guid_que_mudaria_o_caminho_e_recusado_antes_da_requisicao() {
    // Porta sem ninguém: se houvesse requisição, o erro seria de rede.
    let api = ZeroDLQ::new("http://127.0.0.1:1", CHAVE).unwrap();
    let mudanca = MudancaStatus {
        status: Status::Reprocessado,
        motivo: "x".into(),
        usuario: None,
    };
    for guid in ["", "..", "a/b", "a?x=1", "00%2F", "zz"] {
        assert!(matches!(api.detalhe(guid), Err(Erro::Entrada(_))), "{guid}");
        assert!(
            matches!(api.alterar_status(guid, &mudanca), Err(Erro::Entrada(_))),
            "{guid}"
        );
    }
}

#[test]
fn consultar_monta_os_filtros_e_omite_os_vazios() {
    let (api, pedidos) = cliente(vec![(200, json!({"itens": [], "proximo_cursor": null}))]);
    let filtros = FiltrosConsulta {
        de: "2000-01-01T00:00:00+00:00".into(),
        status: vec![Status::Aberto, Status::Reprocessado],
        limite: Some(10),
        grupo: Some(String::new()),
        correlation_id: Some("a b&c".into()),
        ..periodo()
    };

    api.consultar(&filtros).unwrap();

    let p = pedidos.recv().unwrap();
    let query = p
        .linha
        .strip_prefix("GET /v1/mensagens?")
        .unwrap()
        .strip_suffix(" HTTP/1.1")
        .unwrap();
    let mut pares: Vec<&str> = query.split('&').collect();
    pares.sort_unstable();
    assert_eq!(
        pares,
        [
            "ate=2000-01-02T00%3A00%3A00Z",
            "correlation_id=a%20b%26c",
            "de=2000-01-01T00%3A00%3A00%2B00%3A00",
            "limite=10",
            "status=1%2C2",
        ]
    );
    assert!(p.corpo.is_empty());
}

#[test]
fn consultar_todas_segue_o_cursor_mantendo_os_filtros() {
    let (api, pedidos) = cliente(vec![
        (
            200,
            json!({"itens": [falha_json("aa")], "proximo_cursor": "c2"}),
        ),
        (200, json!({"itens": [], "proximo_cursor": "c3"})),
        (
            200,
            json!({"itens": [falha_json("bb")], "proximo_cursor": null}),
        ),
    ]);
    let filtros = FiltrosConsulta {
        status: vec![Status::Aberto],
        ..periodo()
    };

    let guids: Vec<String> = api
        .consultar_todas(filtros)
        .map(|f| f.unwrap().guid)
        .collect();

    assert_eq!(guids, ["aa", "bb"]);
    let linhas: Vec<String> = pedidos.iter().map(|p| p.linha).collect();
    assert!(!linhas[0].contains("cursor="));
    assert!(linhas[1].contains("cursor=c2") && linhas[1].contains("status=1"));
    assert!(linhas[2].contains("cursor=c3"));
}

#[test]
fn consultar_todas_para_no_primeiro_erro() {
    let (api, _pedidos) = cliente(vec![
        (
            200,
            json!({"itens": [falha_json("aa")], "proximo_cursor": "c2"}),
        ),
        (
            503,
            json!({"erro": "indisponivel", "mensagem": "tente depois"}),
        ),
    ]);
    let itens: Vec<Result<Falha>> = api.consultar_todas(periodo()).collect();
    assert_eq!(itens.len(), 2);
    assert!(itens[0].is_ok() && itens[1].is_err());
}

#[test]
fn detalhe_agrupadas_e_sistemas_usam_os_caminhos_do_contrato() {
    let mut detalhe = falha_json(GUID);
    for (campo, valor) in [
        ("chave", json!(null)),
        ("mensagem", json!("linha 1")),
        ("mensagem_base64", json!(false)),
        ("headers", json!({"a": "b"})),
        ("stack_trace", json!(null)),
        ("historico", json!([])),
    ] {
        detalhe[campo] = valor;
    }
    let (api, pedidos) = cliente(vec![
        (200, detalhe),
        (200, json!({"grupos": []})),
        (
            200,
            json!({"sistemas": [{"sistema": "sistema-exemplo", "ultimo_contato_em": null}]}),
        ),
    ]);

    assert_eq!(api.detalhe(GUID).unwrap().falha.guid, GUID);
    let filtros = FiltrosComuns {
        de: DE.into(),
        ate: ATE.into(),
        ..Default::default()
    };
    assert!(api.agrupadas(&filtros).unwrap().is_empty());
    assert_eq!(api.sistemas().unwrap()[0].sistema, "sistema-exemplo");

    let linhas: Vec<String> = pedidos.iter().map(|p| p.linha).collect();
    assert_eq!(linhas[0], format!("GET /v1/mensagens/{GUID} HTTP/1.1"));
    assert!(linhas[1].starts_with("GET /v1/falhas-agrupadas?"));
    assert_eq!(linhas[2], "GET /v1/sistemas HTTP/1.1");
}

#[test]
fn batimento_nao_envia_corpo_e_aceita_204() {
    let (api, pedidos) = cliente(vec![(204, Value::Null)]);
    api.batimento().unwrap();
    let p = pedidos.recv().unwrap();
    assert_eq!(p.linha, "POST /v1/batimento HTTP/1.1");
    assert!(p.corpo.is_empty());
    assert!(!p.cabecalhos.contains("content-type"));
}

fn erro_api(r: Result<()>) -> ErroApi {
    match r {
        Err(Erro::Api(e)) => e,
        outro => panic!("esperava erro da API, veio {outro:?}"),
    }
}

#[test]
fn erro_da_api_traz_status_codigo_e_campos() {
    let corpo = json!({"erro": "validacao", "mensagem": "Campos inválidos.",
                       "campos": [{"campo": "particao", "problema": "obrigatório"}]});
    let (api, _pedidos) = cliente(vec![(400, corpo)]);
    let e = erro_api(api.batimento());
    assert_eq!((e.status, e.erro), (400, CodigoErro::Validacao));
    assert_eq!(e.mensagem, "Campos inválidos.");
    assert_eq!(e.campos[0].campo, "particao");
}

#[test]
fn corpo_que_nao_e_json_vira_erro_interno() {
    let (url, _pedidos) = servidor(vec![
        (502, "<html>proxy</html>".into()),
        (200, "<html>".into()),
    ]);
    let api = ZeroDLQ::new(&url, CHAVE).unwrap();
    let e = erro_api(api.batimento());
    assert_eq!((e.status, e.erro), (502, CodigoErro::Interno));
    let e = erro_api(api.sistemas().map(drop));
    assert_eq!((e.status, e.erro), (200, CodigoErro::Interno));
}

#[test]
fn redirecionamento_nao_e_seguido() {
    for status in [301, 302, 307, 308] {
        let (api, pedidos) = cliente(vec![(status, Value::Null), (204, Value::Null)]);
        assert_eq!(erro_api(api.batimento()).status, status);
        pedidos.recv().unwrap();
        assert!(
            pedidos.recv_timeout(Duration::from_millis(100)).is_err(),
            "seguiu o {status}"
        );
    }
}

#[test]
fn timeout_vira_erro_de_rede() {
    let escuta = TcpListener::bind("127.0.0.1:0").unwrap(); // aceita e nunca responde
    let url = format!("http://{}", escuta.local_addr().unwrap());
    let api = ZeroDLQ::com_timeout(&url, CHAVE, Duration::from_millis(200)).unwrap();
    assert!(matches!(api.batimento(), Err(Erro::Rede(_))));
}

#[test]
fn so_aceita_https_ou_http_na_propria_maquina() {
    for url in [
        "https://zerodlq.exemplo.invalid",
        "https://zerodlq.exemplo.invalid:8443/base/",
        "http://localhost:8080",
        "http://127.0.0.1",
        "http://[::1]:8080",
    ] {
        assert!(ZeroDLQ::new(url, CHAVE).is_ok(), "{url}");
    }
    for url in [
        "",
        "zerodlq.exemplo.invalid",
        "http://zerodlq.exemplo.invalid",
        "http://localhost.exemplo.invalid",
        "http://127.0.0.1.exemplo.invalid",
        "http://localhost@zerodlq.exemplo.invalid",
        "http://usuario:senha@localhost",
        "https://zerodlq.exemplo.invalid?x=1",
        "https://zerodlq.exemplo.invalid#x",
        "ftp://localhost",
        "https://",
    ] {
        assert!(
            matches!(ZeroDLQ::new(url, CHAVE), Err(Erro::Entrada(_))),
            "{url}"
        );
    }
}

#[test]
fn chave_com_espaco_quebra_de_linha_ou_controle_e_recusada_sem_aparecer() {
    for chave in [
        "",
        " ",
        "zdlq_xxxx xxxx",
        " zdlq_xxxx",
        "zdlq_xxxx\n",
        "zdlq_xxxx\r\nx: y",
        "zdlq_xxxx\t",
        "zdlq_xxxx\0",
        "zdlq_xxxx\x7f",
        "zdlq_xxxxé",
    ] {
        let e = ZeroDLQ::new("https://zerodlq.exemplo.invalid", chave).unwrap_err();
        assert!(matches!(e, Erro::Entrada(_)), "{chave:?}");
        assert!(!format!("{e} {e:?}").contains("zdlq_xxxx"), "{chave:?}");
    }
}

#[test]
fn a_chave_nao_aparece_em_debug_nem_em_erro() {
    let api = ZeroDLQ::new("http://127.0.0.1:1", CHAVE).unwrap();
    assert!(!format!("{api:?}").contains(CHAVE));
    let e = api.batimento().unwrap_err();
    assert!(!format!("{e} {e:?}").contains(CHAVE));
}

/// Confere o que o SDK realmente oferece no ClientHello, com os padrões das dependências.
/// Não prova que algum servidor aceite.
#[test]
fn client_hello_oferece_x25519mlkem768() {
    const X25519MLKEM768: u16 = 0x11EC;
    let escuta = TcpListener::bind("127.0.0.1:0").unwrap();
    let url = format!("https://{}", escuta.local_addr().unwrap());
    let captura = thread::spawn(move || {
        let (mut conexao, _) = escuta.accept().unwrap();
        let mut registro = [0; 5];
        conexao.read_exact(&mut registro).unwrap();
        let mut dados = vec![0; usize::from(u16::from_be_bytes([registro[3], registro[4]]))];
        conexao.read_exact(&mut dados).unwrap();
        dados
    });
    let api = ZeroDLQ::com_timeout(&url, CHAVE, Duration::from_secs(5)).unwrap();
    assert!(matches!(api.batimento(), Err(Erro::Rede(_))));
    let hello = captura.join().unwrap();

    let u16_em = |i: usize| u16::from_be_bytes([hello[i], hello[i + 1]]);
    let mut i = 1 + 3 + 2 + 32; // tipo, tamanho, versão, aleatório
    i += 1 + usize::from(hello[i]); // sessão
    i += 2 + usize::from(u16_em(i)); // cifras
    i += 1 + usize::from(hello[i]); // compressão
    i += 2; // tamanho das extensões
    let (mut grupos, mut chaves) = (Vec::new(), Vec::new());
    while i + 4 <= hello.len() {
        let (tipo, tamanho) = (u16_em(i), usize::from(u16_em(i + 2)));
        let fim = i + 4 + tamanho;
        match tipo {
            10 => grupos.extend((i + 6..fim).step_by(2).map(u16_em)),
            51 => {
                let mut j = i + 6;
                while j < fim {
                    chaves.push(u16_em(j));
                    j += 4 + usize::from(u16_em(j + 2));
                }
            }
            _ => {}
        }
        i = fim;
    }
    assert_eq!(
        grupos.first(),
        Some(&X25519MLKEM768),
        "grupos: {grupos:04x?}"
    );
    assert!(chaves.contains(&X25519MLKEM768), "key_share: {chaves:04x?}");
}

fn resumo_json(intervalo: &str, calculado_em: Value) -> Value {
    json!({
        "intervalo": intervalo, "de": DE, "ate": ATE,
        "serie": [{"inicio": DE, "total": 3}, {"inicio": "2000-01-01T01:00:00Z", "total": 0}],
        "total": 3, "total_anterior": 1,
        "por_sistema": [{"sistema": "sistema-exemplo", "total": 3}],
        "por_classe": [{"erro_classe": "sem classe", "total": 3}],
        "por_tipo": [{"tipo_origem": "kafka", "total": 3}],
        "abertas": {
            "calculado_em": calculado_em, "total": 2, "sem_responsavel": 1,
            "por_idade": [
                {"faixa": "1h", "s1": 1, "s2": 0}, {"faixa": "24h", "s1": 0, "s2": 1},
                {"faixa": "7d", "s1": 0, "s2": 0}, {"faixa": "mais", "s1": 0, "s2": 0}
            ]
        }
    })
}

fn periodo_resumo() -> FiltrosResumo {
    FiltrosResumo {
        de: DE.into(),
        ate: ATE.into(),
        ..Default::default()
    }
}

#[test]
fn resumo_le_a_resposta_com_calculado_em_nulo_e_preenchido() {
    let (api, pedidos) = cliente(vec![
        (200, resumo_json("hora", Value::Null)),
        (200, resumo_json("minuto", json!("2000-01-01T00:00:30Z"))),
        (200, resumo_json("dia", Value::Null)),
    ]);
    let r = api.resumo(&periodo_resumo()).unwrap();
    assert_eq!(r.intervalo, Intervalo::Hora);
    assert_eq!((r.de.as_str(), r.ate.as_str()), (DE, ATE));
    assert_eq!((r.serie.len(), r.serie[1].total), (2, 0));
    assert_eq!((r.total, r.total_anterior), (3, 1));
    assert_eq!(r.por_sistema[0].sistema, "sistema-exemplo");
    assert_eq!(r.por_classe[0].erro_classe, "sem classe");
    assert_eq!(r.por_tipo[0].tipo_origem, TipoOrigem::Kafka);
    assert_eq!(r.abertas.calculado_em, None);
    assert_eq!((r.abertas.total, r.abertas.sem_responsavel), (2, 1));
    assert_eq!(r.abertas.por_idade.len(), 4);
    assert_eq!(r.abertas.por_idade[1].faixa, "24h");
    assert_eq!(r.abertas.por_idade[1].s2, 1);

    let r = api.resumo(&periodo_resumo()).unwrap();
    assert_eq!(r.intervalo, Intervalo::Minuto);
    assert_eq!(
        r.abertas.calculado_em.as_deref(),
        Some("2000-01-01T00:00:30Z")
    );
    assert_eq!(
        api.resumo(&periodo_resumo()).unwrap().intervalo,
        Intervalo::Dia
    );

    let p = pedidos.recv().unwrap();
    assert!(p.linha.starts_with("GET /v1/resumo?"), "{}", p.linha);
    assert!(
        p.cabecalhos
            .contains(&format!("authorization: bearer {CHAVE}"))
    );
}

#[test]
fn resumo_envia_so_de_ate_e_os_filtros_pedidos() {
    let (api, pedidos) = cliente(vec![
        (200, resumo_json("hora", Value::Null)),
        (200, resumo_json("hora", Value::Null)),
    ]);
    let filtros = FiltrosResumo {
        tipo_origem: Some(TipoOrigem::Kafka),
        sistema: Some("sistema-exemplo".into()),
        ..periodo_resumo()
    };
    api.resumo(&filtros).unwrap();
    api.resumo(&periodo_resumo()).unwrap();
    let query = |linha: String| {
        let alvo = linha.split(' ').nth(1).unwrap().to_owned();
        let mut pares: Vec<String> = alvo
            .split_once('?')
            .unwrap()
            .1
            .split('&')
            .map(Into::into)
            .collect();
        pares.sort();
        pares.join("&")
    };
    assert_eq!(
        query(pedidos.recv().unwrap().linha),
        "ate=2000-01-02T00%3A00%3A00Z&de=2000-01-01T00%3A00%3A00Z&sistema=sistema-exemplo&tipo_origem=kafka"
    );
    // Sem status nem limite: a API devolve 400 se aparecerem.
    assert_eq!(
        query(pedidos.recv().unwrap().linha),
        "ate=2000-01-02T00%3A00%3A00Z&de=2000-01-01T00%3A00%3A00Z"
    );
}

#[test]
fn resumo_recusa_status_e_limite_na_entrada_serializada() {
    for extra in [r#""status":[1]"#, r#""limite":10"#] {
        let json = format!(r#"{{"de":"{DE}","ate":"{ATE}",{extra}}}"#);
        assert!(
            serde_json::from_str::<FiltrosResumo>(&json).is_err(),
            "{json}"
        );
    }
}

#[test]
fn resumo_consulta_pesada_e_validacao_viram_erro_da_api_sem_repeticao() {
    let (api, pedidos) = cliente(vec![
        (
            503,
            json!({"erro": "consulta_pesada", "mensagem": "A consulta passou do tempo."}),
        ),
        (
            400,
            json!({"erro": "validacao", "mensagem": "Campos inválidos.",
                   "campos": [{"campo": "de", "problema": "obrigatório"}]}),
        ),
    ]);
    let e = erro_api(api.resumo(&periodo_resumo()).map(drop));
    assert_eq!((e.status, e.erro), (503, CodigoErro::ConsultaPesada));
    assert_eq!(e.mensagem, "A consulta passou do tempo.");
    assert_eq!(serde_json::to_value(&e).unwrap()["erro"], "consulta_pesada");
    let e = erro_api(api.resumo(&FiltrosResumo::default()).map(drop));
    assert_eq!((e.status, e.erro), (400, CodigoErro::Validacao));
    assert_eq!(e.campos[0].campo, "de");
    assert_eq!(pedidos.try_iter().count(), 2);
}
