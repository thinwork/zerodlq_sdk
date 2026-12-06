package br.com.thinwork.zerodlq;

import com.google.gson.Gson;
import com.google.gson.GsonBuilder;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParseException;
import com.google.gson.JsonParser;
import com.google.gson.reflect.TypeToken;
import java.io.IOException;
import java.io.InterruptedIOException;
import java.io.UncheckedIOException;
import java.lang.reflect.Type;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import java.util.Map;
import java.util.NoSuchElementException;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.stream.Collectors;
import java.util.stream.StreamSupport;

/**
 * Cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
 * Uso apenas no servidor. Pode ser compartilhado entre threads: crie um e reutilize.
 *
 * <p>Erro da API: {@link ZeroDLQException}. Rede e timeout: {@link UncheckedIOException}.
 * Não há repetição automática.
 */
public final class ZeroDLQ {
    private static final Duration TIMEOUT_PADRAO = Duration.ofSeconds(10);
    private static final Gson GSON = new GsonBuilder().disableHtmlEscaping().create();

    private final String url;
    // transient: fica fora de serialização por reflexão.
    private final transient String autorizacao;
    private final Duration timeout;
    private final HttpClient http =
            HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NEVER).build();

    public ZeroDLQ(String url, String chave) {
        this(url, chave, TIMEOUT_PADRAO);
    }

    /**
     * @param url endereço da instalação, por exemplo {@code https://zerodlq.exemplo.invalid}
     * @param chave chave {@code zdlq_...} do sistema; leia de variável de ambiente ou cofre
     * @param timeout tempo máximo por requisição
     */
    public ZeroDLQ(String url, String chave, Duration timeout) {
        this.url = validarUrl(url);
        // Sem esta checagem, o HttpClient devolveria a chave dentro da mensagem de erro do cabeçalho.
        if (chave == null || !chave.matches("[!-~]+")) {
            throw new IllegalArgumentException(
                    "ZeroDLQ: chave ausente ou com espaço, quebra de linha ou caractere inválido");
        }
        if (timeout == null || timeout.isZero() || timeout.isNegative()) {
            throw new IllegalArgumentException("ZeroDLQ: timeout deve ser positivo");
        }
        this.autorizacao = "Bearer " + chave;
        this.timeout = timeout;
    }

    /** Não é repetida automaticamente: a API aceita duplicata. */
    public FalhaIncluida incluirFalha(NovaFalha falha) {
        return pedir("POST", "/v1/mensagens", falha, FalhaIncluida.class);
    }

    public StatusAlterado alterarStatus(String guid, MudancaStatus mudanca) {
        return pedir("PATCH", "/v1/mensagens/" + segmento(guid) + "/status", mudanca, StatusAlterado.class);
    }

    /** Uma página. Para percorrer todas, use {@link #consultarTodas}. */
    public Pagina consultar(FiltrosConsulta filtros) {
        return pagina(GSON.toJsonTree(filtros).getAsJsonObject());
    }

    /** Percorre o cursor, buscando cada página só quando necessário. */
    public Iterable<Falha> consultarTodas(FiltrosConsulta filtros) {
        // Cópia dos filtros: o objeto de quem chamou não muda.
        JsonObject base = GSON.toJsonTree(filtros).getAsJsonObject();
        return () -> {
            JsonObject parametros = base.deepCopy();
            return new Iterator<Falha>() {
                private Iterator<Falha> itens = List.<Falha>of().iterator();
                private boolean acabou;

                @Override
                public boolean hasNext() {
                    while (!itens.hasNext() && !acabou) {
                        Pagina p = pagina(parametros);
                        itens = p.itens.iterator();
                        acabou = p.proximo_cursor == null || p.proximo_cursor.isEmpty();
                        if (!acabou) {
                            parametros.addProperty("cursor", p.proximo_cursor);
                        }
                    }
                    return itens.hasNext();
                }

                @Override
                public Falha next() {
                    if (!hasNext()) {
                        throw new NoSuchElementException();
                    }
                    return itens.next();
                }
            };
        };
    }

    public FalhaDetalhe detalhe(String guid) {
        return pedir("GET", "/v1/mensagens/" + segmento(guid), null, FalhaDetalhe.class);
    }

    public List<Grupo> agrupadas(FiltrosComuns filtros) {
        String caminho = "/v1/falhas-agrupadas" + query(GSON.toJsonTree(filtros).getAsJsonObject());
        return lista(caminho, "grupos", new TypeToken<List<Grupo>>() {}.getType());
    }

    /**
     * Totais e série de chegadas no período, mais a situação atual das falhas abertas. Um 503
     * {@code consulta_pesada} (ZeroDLQException) pede período menor ou filtro de sistema; repetir não ajuda.
     */
    public Resumo resumo(FiltrosResumo filtros) {
        Resumo r = pedir("GET", "/v1/resumo" + query(GSON.toJsonTree(filtros).getAsJsonObject()), null, Resumo.class);
        if (r.serie == null || r.abertas == null) {
            throw inesperada(200);
        }
        return r;
    }

    /** Avisa que o processo está vivo. */
    public void batimento() {
        enviar("POST", "/v1/batimento", null);
    }

    public List<Sistema> sistemas() {
        return lista("/v1/sistemas", "sistemas", new TypeToken<List<Sistema>>() {}.getType());
    }

    @Override
    public String toString() {
        return "ZeroDLQ[url=" + url + "]";
    }

    private Pagina pagina(JsonObject parametros) {
        String caminho = "/v1/mensagens" + query(parametros);
        Pagina p = pedir("GET", caminho, null, Pagina.class);
        if (p.itens == null) {
            throw inesperada(200);
        }
        return p;
    }

    private <T> List<T> lista(String caminho, String campo, Type tipo) {
        JsonElement itens = pedir("GET", caminho, null, JsonObject.class).get(campo);
        if (itens == null || !itens.isJsonArray()) {
            throw inesperada(200);
        }
        return converter(itens, tipo, 200);
    }

    private <T> T pedir(String metodo, String caminho, Object corpo, Class<T> tipo) {
        HttpResponse<String> resposta = enviar(metodo, caminho, corpo);
        JsonObject json = objeto(resposta.body());
        if (json == null) {
            throw inesperada(resposta.statusCode());
        }
        return converter(json, tipo, resposta.statusCode());
    }

    /** Envia e devolve somente respostas 204 ou 2xx com corpo JSON. */
    private HttpResponse<String> enviar(String metodo, String caminho, Object corpo) {
        HttpRequest.Builder pedido = HttpRequest.newBuilder(URI.create(url + caminho))
                .timeout(timeout)
                .header("Authorization", autorizacao)
                .header("Accept", "application/json");
        if (corpo == null) {
            pedido.method(metodo, HttpRequest.BodyPublishers.noBody());
        } else {
            pedido.header("Content-Type", "application/json")
                    .method(metodo, HttpRequest.BodyPublishers.ofString(GSON.toJson(corpo)));
        }

        // HttpRequest.timeout só cobre até os cabeçalhos; o get() abaixo limita também o corpo.
        CompletableFuture<HttpResponse<String>> futuro =
                http.sendAsync(pedido.build(), HttpResponse.BodyHandlers.ofString(StandardCharsets.UTF_8));
        HttpResponse<String> resposta;
        try {
            resposta = futuro.get(timeout.toNanos(), TimeUnit.NANOSECONDS);
        } catch (TimeoutException e) {
            // shortcut: não verificado se no Java 11 o cancel fecha a conexão com o corpo parado; a
            // chamada retorna no prazo de qualquer forma. Conferir se conexões presas aparecerem.
            futuro.cancel(true);
            throw new UncheckedIOException(new HttpTimeoutException("ZeroDLQ: tempo esgotado"));
        } catch (InterruptedException e) {
            futuro.cancel(true);
            Thread.currentThread().interrupt();
            throw new UncheckedIOException(new InterruptedIOException("ZeroDLQ: requisição interrompida"));
        } catch (ExecutionException e) {
            Throwable causa = e.getCause();
            throw new UncheckedIOException(
                    causa instanceof IOException ? (IOException) causa : new IOException(causa));
        }

        int status = resposta.statusCode();
        if (status == 204) {
            return resposta;
        }
        JsonObject json = objeto(resposta.body());
        if (status >= 200 && status < 300 && json != null) {
            return resposta;
        }
        throw new ZeroDLQException(
                status,
                texto(json, "erro", "interno"),
                texto(json, "mensagem", "Resposta inesperada (HTTP " + status + ")"),
                campos(json));
    }

    /** Nulo quando o corpo não é um objeto JSON (proxy, página de erro). */
    private static JsonObject objeto(String corpo) {
        try {
            JsonElement json = JsonParser.parseString(corpo);
            return json.isJsonObject() ? json.getAsJsonObject() : null;
        } catch (JsonParseException e) {
            return null;
        }
    }

    private static <T> T converter(JsonElement json, Type tipo, int status) {
        try {
            return GSON.fromJson(json, tipo);
        } catch (JsonParseException | NumberFormatException e) {
            throw inesperada(status);
        }
    }

    private static ZeroDLQException inesperada(int status) {
        return new ZeroDLQException(status, "interno", "Resposta inesperada (HTTP " + status + ")", null);
    }

    private static String texto(JsonObject json, String campo, String padrao) {
        JsonElement valor = json == null ? null : json.get(campo);
        return valor != null && valor.isJsonPrimitive() ? valor.getAsString() : padrao;
    }

    private static List<ZeroDLQException.CampoInvalido> campos(JsonObject json) {
        JsonElement valor = json == null ? null : json.get("campos");
        List<ZeroDLQException.CampoInvalido> campos = new ArrayList<>();
        if (valor != null && valor.isJsonArray()) {
            for (JsonElement item : valor.getAsJsonArray()) {
                if (item.isJsonObject()) {
                    ZeroDLQException.CampoInvalido c = new ZeroDLQException.CampoInvalido();
                    c.campo = texto(item.getAsJsonObject(), "campo", null);
                    c.problema = texto(item.getAsJsonObject(), "problema", null);
                    campos.add(c);
                }
            }
        }
        return campos;
    }

    // As mensagens não repetem a url: se a chave for passada no lugar dela, não vaza.
    private static String validarUrl(String url) {
        String erro = "ZeroDLQ: url inválida; use https:// (http:// só para localhost, 127.0.0.1 e [::1])";
        if (url == null) {
            throw new IllegalArgumentException(erro);
        }
        URI uri;
        try {
            uri = URI.create(url);
        } catch (IllegalArgumentException e) {
            throw new IllegalArgumentException(erro);
        }
        String host = uri.getHost();
        boolean local = host != null
                && (host.equalsIgnoreCase("localhost") || host.equals("127.0.0.1") || host.equals("[::1]"));
        boolean seguro = "https".equalsIgnoreCase(uri.getScheme())
                || ("http".equalsIgnoreCase(uri.getScheme()) && local);
        if (host == null || !seguro || uri.getRawUserInfo() != null
                || uri.getRawQuery() != null || uri.getRawFragment() != null) {
            throw new IllegalArgumentException(erro);
        }
        return url.replaceAll("/+$", "");
    }

    // Impede que um valor vindo de fora mude o caminho da requisição.
    private static String segmento(String guid) {
        if (guid == null || !guid.matches("[0-9a-fA-F-]+")) {
            throw new IllegalArgumentException("ZeroDLQ: guid inválido");
        }
        return guid;
    }

    private static String query(JsonObject parametros) {
        List<String> pares = new ArrayList<>();
        for (Map.Entry<String, JsonElement> p : parametros.entrySet()) {
            JsonElement valor = p.getValue();
            String texto = valor.isJsonArray()
                    ? StreamSupport.stream(valor.getAsJsonArray().spliterator(), false)
                            .map(JsonElement::getAsString)
                            .collect(Collectors.joining(","))
                    : valor.getAsString();
            if (!texto.isEmpty()) {
                pares.add(p.getKey() + "=" + URLEncoder.encode(texto, StandardCharsets.UTF_8));
            }
        }
        return "?" + String.join("&", pares);
    }
}
