//! Cliente da API v1 do ZeroDLQ. Contrato: `openapi.yaml` na raiz do repositório.
//!
//! Uso apenas no servidor: a chave dá acesso aos dados do sistema.
//!
//! ```no_run
//! use zerodlq::{NovaFalha, TipoOrigem, ZeroDLQ};
//!
//! # fn main() -> zerodlq::Result<()> {
//! let api = ZeroDLQ::new("https://zerodlq.exemplo.invalid", "zdlq_xxxxxxxx")?;
//! let mut falha = NovaFalha::new(TipoOrigem::Job, "job-exemplo", "linha 1", "exemplo");
//! falha.id_origem = Some("execucao-000".into());
//! let incluida = api.incluir_falha(&falha)?;
//! println!("{}", incluida.guid);
//! # Ok(())
//! # }
//! ```

use std::collections::BTreeMap;
use std::fmt;
use std::sync::Arc;
use std::time::Duration;

use serde::de::DeserializeOwned;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use ureq::http::{self, HeaderValue, Method, Uri, header};
use ureq::tls::{RootCerts, TlsConfig};

/// Tempo máximo por requisição quando nenhum é informado.
pub const TIMEOUT_PADRAO: Duration = Duration::from_secs(10);

pub type Result<T> = std::result::Result<T, Erro>;

/// 1 aberto, 2 reprocessado, 3 fechado, 4 cancelado. No JSON é o número.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(try_from = "u8", into = "u8")]
pub enum Status {
    Aberto = 1,
    Reprocessado = 2,
    Fechado = 3,
    Cancelado = 4,
}

impl TryFrom<u8> for Status {
    type Error = String;

    fn try_from(n: u8) -> std::result::Result<Self, String> {
        match n {
            1 => Ok(Self::Aberto),
            2 => Ok(Self::Reprocessado),
            3 => Ok(Self::Fechado),
            4 => Ok(Self::Cancelado),
            _ => Err(format!("status fora do domínio: {n}")),
        }
    }
}

impl From<Status> for u8 {
    fn from(status: Status) -> u8 {
        status as u8
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum TipoOrigem {
    Kafka,
    Mensageria,
    Api,
    Sql,
    Job,
}

/// Falha a incluir. Por tipo, validado pela API: kafka exige `grupo`, `particao` e
/// `offset_origem`; os demais não aceitam `particao` nem `offset_origem`; api, sql e job
/// exigem `id_origem`.
#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct NovaFalha {
    pub tipo_origem: TipoOrigem,
    pub origem: String,
    pub mensagem: String,
    pub erro_mensagem: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub grupo: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub particao: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub offset_origem: Option<u64>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub id_origem: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub chave: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub mensagem_base64: Option<bool>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub headers: Option<BTreeMap<String, String>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub erro_classe: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub stack_trace: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub tentativas: Option<u64>,
    /// ISO 8601 com fuso.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ocorrido_em: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub correlation_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub responsavel: Option<String>,
}

impl NovaFalha {
    /// Só os campos obrigatórios para todo tipo; preencha os demais depois.
    pub fn new(
        tipo_origem: TipoOrigem,
        origem: impl Into<String>,
        mensagem: impl Into<String>,
        erro_mensagem: impl Into<String>,
    ) -> Self {
        Self {
            tipo_origem,
            origem: origem.into(),
            mensagem: mensagem.into(),
            erro_mensagem: erro_mensagem.into(),
            grupo: None,
            particao: None,
            offset_origem: None,
            id_origem: None,
            chave: None,
            mensagem_base64: None,
            headers: None,
            erro_classe: None,
            stack_trace: None,
            tentativas: None,
            ocorrido_em: None,
            correlation_id: None,
            responsavel: None,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct MudancaStatus {
    pub status: Status,
    pub motivo: String,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub usuario: Option<String>,
}

/// Filtros de `agrupadas`. `de` e `ate` são obrigatórios (ISO 8601, janela de até 31 dias).
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FiltrosComuns {
    pub de: String,
    pub ate: String,
    #[serde(default)]
    pub status: Vec<Status>,
    pub tipo_origem: Option<TipoOrigem>,
    /// Só vale para a chave do painel.
    pub sistema: Option<String>,
    /// 1 a 200, padrão 50.
    pub limite: Option<u32>,
}

/// Filtros de `consultar`. Use `..Default::default()` para os que não interessam.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FiltrosConsulta {
    pub de: String,
    pub ate: String,
    #[serde(default)]
    pub status: Vec<Status>,
    pub tipo_origem: Option<TipoOrigem>,
    /// Só vale para a chave do painel.
    pub sistema: Option<String>,
    /// 1 a 200, padrão 50.
    pub limite: Option<u32>,
    pub origem: Option<String>,
    pub grupo: Option<String>,
    pub erro_classe: Option<String>,
    pub id_origem: Option<String>,
    pub correlation_id: Option<String>,
    pub assinatura: Option<String>,
    pub cursor: Option<String>,
}

/// Filtros de `resumo`. `de` e `ate` são obrigatórios (ISO 8601). Esta rota não tem
/// `status` nem `limite`: a API os recusa, e aqui eles nem existem.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub struct FiltrosResumo {
    pub de: String,
    pub ate: String,
    pub tipo_origem: Option<TipoOrigem>,
    /// Só vale para a chave do painel.
    pub sistema: Option<String>,
}

/// Largura dos baldes da série, decidida pela janela pedida.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Intervalo {
    Minuto,
    Hora,
    Dia,
}

/// Resposta de `resumo`. `de` e `ate` são a janela efetiva, que pode ser maior que a pedida.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Resumo {
    pub intervalo: Intervalo,
    pub de: String,
    pub ate: String,
    pub serie: Vec<BaldeResumo>,
    pub total: u64,
    pub total_anterior: u64,
    pub por_sistema: Vec<TotalSistema>,
    pub por_classe: Vec<TotalClasse>,
    pub por_tipo: Vec<TotalTipoOrigem>,
    pub abertas: Abertas,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BaldeResumo {
    pub inicio: String,
    pub total: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TotalSistema {
    pub sistema: String,
    pub total: u64,
}

/// Classe ausente vem como o texto `sem classe`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TotalClasse {
    pub erro_classe: String,
    pub total: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct TotalTipoOrigem {
    pub tipo_origem: TipoOrigem,
    pub total: u64,
}

/// Situação atual das falhas em status 1 e 2; ignora `de` e `ate`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Abertas {
    /// `None` até o primeiro cálculo.
    pub calculado_em: Option<String>,
    pub total: u64,
    pub sem_responsavel: u64,
    pub por_idade: Vec<FaixaIdade>,
}

/// `faixa` é `1h`, `24h`, `7d` ou `mais`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FaixaIdade {
    pub faixa: String,
    pub s1: u64,
    pub s2: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FalhaIncluida {
    pub guid: String,
    pub registrado_em: String,
    pub status: Status,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct StatusAlterado {
    pub guid: String,
    pub status_anterior: Status,
    pub status: Status,
    pub alterado_em: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Falha {
    pub guid: String,
    pub registrado_em: String,
    pub sistema: String,
    pub tipo_origem: TipoOrigem,
    pub origem: String,
    pub grupo: Option<String>,
    pub particao: Option<u64>,
    pub offset_origem: Option<u64>,
    pub id_origem: Option<String>,
    pub erro_classe: Option<String>,
    pub erro_mensagem: String,
    pub tentativas: Option<u64>,
    pub ocorrido_em: Option<String>,
    pub correlation_id: Option<String>,
    pub responsavel: Option<String>,
    pub assinatura: String,
    pub status: Status,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Historico {
    pub status_anterior: Option<Status>,
    pub status_novo: Status,
    pub motivo: Option<String>,
    pub alterado_por_sistema: Option<String>,
    pub alterado_por_usuario: Option<String>,
    pub alterado_em: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FalhaDetalhe {
    #[serde(flatten)]
    pub falha: Falha,
    pub chave: Option<String>,
    pub mensagem: String,
    pub mensagem_base64: bool,
    pub headers: Option<BTreeMap<String, String>>,
    pub stack_trace: Option<String>,
    pub historico: Vec<Historico>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Pagina {
    pub itens: Vec<Falha>,
    /// `None` na última página.
    pub proximo_cursor: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Grupo {
    pub assinatura: String,
    pub sistema: String,
    pub origem: Option<String>,
    pub erro_classe: Option<String>,
    pub exemplo_erro_mensagem: Option<String>,
    pub total: u64,
    /// Chaves "1" a "4".
    pub por_status: BTreeMap<String, u64>,
    pub primeiro_registro: String,
    pub ultimo_registro: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Sistema {
    pub sistema: String,
    pub ultimo_contato_em: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CodigoErro {
    Validacao,
    NaoAutenticado,
    NaoEncontrada,
    TransicaoInvalida,
    MuitoGrande,
    TipoNaoSuportado,
    Indisponivel,
    /// 503: o período é grande demais; reduza a janela ou filtre um sistema. Repetir não ajuda.
    ConsultaPesada,
    /// Também usado para código desconhecido e corpo que não é JSON.
    #[default]
    #[serde(other)]
    Interno,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct CampoInvalido {
    pub campo: String,
    pub problema: String,
}

/// Resposta de erro da API.
#[derive(Debug, Clone, Serialize)]
pub struct ErroApi {
    /// Status HTTP.
    pub status: u16,
    pub erro: CodigoErro,
    pub mensagem: String,
    pub campos: Vec<CampoInvalido>,
}

#[derive(Debug)]
pub enum Erro {
    /// A API respondeu com erro (inclui 3xx, que não é seguido).
    Api(ErroApi),
    /// Argumento recusado antes de qualquer requisição.
    Entrada(String),
    /// Rede, TLS ou timeout. Numa inclusão, não dá para saber se ela chegou.
    Rede(Box<dyn std::error::Error + Send + Sync>),
}

impl fmt::Display for Erro {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Api(e) => write!(f, "ZeroDLQ (HTTP {}): {}", e.status, e.mensagem),
            Self::Entrada(m) => write!(f, "ZeroDLQ: {m}"),
            Self::Rede(e) => write!(f, "ZeroDLQ: falha de comunicação: {e}"),
        }
    }
}

impl std::error::Error for Erro {
    fn source(&self) -> Option<&(dyn std::error::Error + 'static)> {
        match self {
            Self::Rede(e) => Some(e.as_ref()),
            _ => None,
        }
    }
}

/// Cliente da API. Pode ser compartilhado entre threads. Não repete requisições.
pub struct ZeroDLQ {
    agente: ureq::Agent,
    url: String,
    autorizacao: HeaderValue,
}

// Escrito à mão para a chave nunca aparecer.
impl fmt::Debug for ZeroDLQ {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("ZeroDLQ")
            .field("url", &self.url)
            .finish_non_exhaustive()
    }
}

impl ZeroDLQ {
    /// `url` é o endereço da instalação (`https://`); `chave` é a `zdlq_...` do sistema.
    pub fn new(url: &str, chave: &str) -> Result<Self> {
        Self::com_timeout(url, chave, TIMEOUT_PADRAO)
    }

    pub fn com_timeout(url: &str, chave: &str, timeout: Duration) -> Result<Self> {
        let url = url.trim_end_matches('/');
        let local = validar_url(url)?;
        if chave.is_empty() || !chave.bytes().all(|b| b.is_ascii_graphic()) {
            return Err(Erro::Entrada(
                "chave vazia ou com caractere inválido".into(),
            ));
        }
        let mut autorizacao = HeaderValue::from_str(&format!("Bearer {chave}"))
            .map_err(|_| Erro::Entrada("chave com caractere inválido".into()))?;
        autorizacao.set_sensitive(true);

        // O provedor que a aplicação tiver instalado; senão, aws-lc-rs com os padrões do rustls.
        let provedor = rustls::crypto::CryptoProvider::get_default()
            .cloned()
            .unwrap_or_else(|| Arc::new(rustls::crypto::aws_lc_rs::default_provider()));
        let tls = TlsConfig::builder()
            .root_certs(RootCerts::PlatformVerifier)
            .unversioned_rustls_crypto_provider(provedor)
            .build();

        let mut config = ureq::Agent::config_builder()
            .timeout_global(Some(timeout))
            .max_redirects(0)
            .http_status_as_error(false)
            .user_agent(concat!("zerodlq-rust/", env!("CARGO_PKG_VERSION")))
            .tls_config(tls);
        if local {
            // Sem isto, HTTP_PROXY do ambiente levaria a chave em texto claro para o proxy.
            config = config.proxy(None);
        }
        Ok(Self {
            agente: config.build().into(),
            url: url.to_owned(),
            autorizacao,
        })
    }

    /// Não é repetida automaticamente: a API aceita duplicata.
    pub fn incluir_falha(&self, falha: &NovaFalha) -> Result<FalhaIncluida> {
        self.obter(Method::POST, "/v1/mensagens", Some(corpo(falha)?))
    }

    pub fn alterar_status(&self, guid: &str, mudanca: &MudancaStatus) -> Result<StatusAlterado> {
        let caminho = format!("/v1/mensagens/{}/status", segmento(guid)?);
        self.obter(Method::PATCH, &caminho, Some(corpo(mudanca)?))
    }

    /// Uma página. Para percorrer todas, use [`ZeroDLQ::consultar_todas`].
    pub fn consultar(&self, filtros: &FiltrosConsulta) -> Result<Pagina> {
        self.obter(
            Method::GET,
            &format!("/v1/mensagens{}", query(filtros)?),
            None,
        )
    }

    /// Percorre o cursor, pedindo cada página só quando necessário. Para no primeiro erro.
    pub fn consultar_todas(
        &self,
        filtros: FiltrosConsulta,
    ) -> impl Iterator<Item = Result<Falha>> + '_ {
        let mut proxima = Some(filtros);
        std::iter::from_fn(move || {
            let filtros = proxima.take()?;
            Some(self.consultar(&filtros).map(|pagina| {
                proxima =
                    pagina
                        .proximo_cursor
                        .filter(|c| !c.is_empty())
                        .map(|c| FiltrosConsulta {
                            cursor: Some(c),
                            ..filtros
                        });
                pagina.itens
            }))
        })
        .flat_map(|pagina| match pagina {
            Ok(itens) => itens.into_iter().map(Ok).collect(),
            Err(erro) => vec![Err(erro)],
        })
    }

    pub fn detalhe(&self, guid: &str) -> Result<FalhaDetalhe> {
        let caminho = format!("/v1/mensagens/{}", segmento(guid)?);
        self.obter(Method::GET, &caminho, None)
    }

    pub fn agrupadas(&self, filtros: &FiltrosComuns) -> Result<Vec<Grupo>> {
        #[derive(Deserialize)]
        struct Resposta {
            grupos: Vec<Grupo>,
        }
        let caminho = format!("/v1/falhas-agrupadas{}", query(filtros)?);
        Ok(self.obter::<Resposta>(Method::GET, &caminho, None)?.grupos)
    }

    /// Totais e série do período e situação atual das abertas. Período grande pode dar
    /// `CodigoErro::ConsultaPesada` (503).
    pub fn resumo(&self, filtros: &FiltrosResumo) -> Result<Resumo> {
        self.obter(Method::GET, &format!("/v1/resumo{}", query(filtros)?), None)
    }

    pub fn batimento(&self) -> Result<()> {
        let (status, bytes) = self.requisitar(Method::POST, "/v1/batimento", None)?;
        if (200..300).contains(&status) {
            Ok(())
        } else {
            Err(erro_api(status, &bytes))
        }
    }

    pub fn sistemas(&self) -> Result<Vec<Sistema>> {
        #[derive(Deserialize)]
        struct Resposta {
            sistemas: Vec<Sistema>,
        }
        Ok(self
            .obter::<Resposta>(Method::GET, "/v1/sistemas", None)?
            .sistemas)
    }

    fn obter<T: DeserializeOwned>(
        &self,
        metodo: Method,
        caminho: &str,
        corpo: Option<Vec<u8>>,
    ) -> Result<T> {
        let (status, bytes) = self.requisitar(metodo, caminho, corpo)?;
        if (200..300).contains(&status)
            && let Ok(valor) = serde_json::from_slice(&bytes)
        {
            return Ok(valor);
        }
        Err(erro_api(status, &bytes))
    }

    fn requisitar(
        &self,
        metodo: Method,
        caminho: &str,
        corpo: Option<Vec<u8>>,
    ) -> Result<(u16, Vec<u8>)> {
        let get = metodo == Method::GET;
        let mut pedido = http::Request::builder()
            .method(metodo)
            .uri(format!("{}{caminho}", self.url))
            .header(header::AUTHORIZATION, self.autorizacao.clone())
            .header(header::ACCEPT, "application/json");
        if corpo.is_some() {
            pedido = pedido.header(header::CONTENT_TYPE, "application/json");
        }
        let resposta = if get {
            self.agente.run(pedido.body(()).map_err(rede)?)
        } else {
            // POST sem corpo (batimento) vai com Content-Length: 0.
            self.agente
                .run(pedido.body(corpo.unwrap_or_default()).map_err(rede)?)
        };
        let mut resposta = resposta.map_err(rede)?;
        let status = resposta.status().as_u16();
        let bytes = resposta.body_mut().read_to_vec().map_err(rede)?;
        Ok((status, bytes))
    }
}

fn rede(erro: impl std::error::Error + Send + Sync + 'static) -> Erro {
    Erro::Rede(Box::new(erro))
}

fn erro_api(status: u16, bytes: &[u8]) -> Erro {
    #[derive(Deserialize, Default)]
    #[serde(default)]
    struct Corpo {
        erro: CodigoErro,
        mensagem: Option<String>,
        campos: Option<Vec<CampoInvalido>>,
    }
    let corpo: Corpo = serde_json::from_slice(bytes).unwrap_or_default();
    Erro::Api(ErroApi {
        status,
        erro: corpo.erro,
        mensagem: corpo
            .mensagem
            .unwrap_or_else(|| format!("Resposta inesperada (HTTP {status})")),
        campos: corpo.campos.unwrap_or_default(),
    })
}

fn corpo(valor: &impl Serialize) -> Result<Vec<u8>> {
    serde_json::to_vec(valor).map_err(|e| Erro::Entrada(e.to_string()))
}

/// Devolve `true` quando o host é a própria máquina. A mensagem não repete a URL recebida.
fn validar_url(url: &str) -> Result<bool> {
    let invalida = || {
        Erro::Entrada(
            "url inválida: use https:// (http:// só para localhost, 127.0.0.1 e [::1])".into(),
        )
    };
    let uri: Uri = url.parse().map_err(|_| invalida())?;
    let autoridade = uri.authority().ok_or_else(invalida)?;
    if autoridade.as_str().contains('@') || url.contains(['?', '#']) {
        return Err(invalida());
    }
    let local = matches!(uri.host(), Some("localhost" | "127.0.0.1" | "[::1]"));
    match uri.scheme_str() {
        Some("https") if !autoridade.host().is_empty() => Ok(local),
        Some("http") if local => Ok(true),
        _ => Err(invalida()),
    }
}

/// Impede que um valor vindo de fora mude o caminho da requisição.
fn segmento(guid: &str) -> Result<&str> {
    if !guid.is_empty() && guid.bytes().all(|b| b.is_ascii_hexdigit() || b == b'-') {
        Ok(guid)
    } else {
        Err(Erro::Entrada("guid inválido".into()))
    }
}

/// Monta a query a partir dos campos preenchidos; listas saem separadas por vírgula.
fn query(filtros: &impl Serialize) -> Result<String> {
    let Value::Object(campos) =
        serde_json::to_value(filtros).map_err(|e| Erro::Entrada(e.to_string()))?
    else {
        return Ok(String::new());
    };
    let pares: Vec<String> = campos
        .into_iter()
        .filter_map(|(nome, valor)| {
            let texto = match valor {
                Value::Null => String::new(),
                Value::String(s) => s,
                Value::Array(itens) => itens
                    .iter()
                    .map(Value::to_string)
                    .collect::<Vec<_>>()
                    .join(","),
                outro => outro.to_string(),
            };
            (!texto.is_empty()).then(|| format!("{nome}={}", codificar(&texto)))
        })
        .collect();
    Ok(format!("?{}", pares.join("&")))
}

fn codificar(texto: &str) -> String {
    texto
        .bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => {
                char::from(b).to_string()
            }
            _ => format!("%{b:02X}"),
        })
        .collect()
}
