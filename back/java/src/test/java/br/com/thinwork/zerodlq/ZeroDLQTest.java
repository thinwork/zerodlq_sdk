package br.com.thinwork.zerodlq;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertInstanceOf;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.google.gson.JsonParser;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.io.UncheckedIOException;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.http.HttpTimeoutException;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.List;
import java.util.stream.Collectors;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** Sem rede externa: um servidor HTTP em 127.0.0.1 faz o papel da API. */
class ZeroDLQTest {
    private static final String CHAVE = "zdlq_xxxxxxxx";
    private static final String GUID = "00000000-0000-0000-0000-000000000000";
    private static final String DE = "2000-01-01T00:00:00+03:00";
    private static final String ATE = "2000-01-02T00:00:00Z";

    private static final class Chamada {
        String metodo;
        String caminho;
        String query;
        String autorizacao;
        String contentType;
        String corpo;
    }

    private static final class Resposta {
        final int status;
        final String corpo;

        Resposta(int status, String corpo) {
            this.status = status;
            this.corpo = corpo;
        }
    }

    private final List<Chamada> chamadas = new ArrayList<>();
    private final Deque<Resposta> respostas = new ArrayDeque<>();
    private HttpServer servidor;
    private String url;
    private ZeroDLQ api;

    @BeforeEach
    void subir() throws IOException {
        servidor = HttpServer.create(new InetSocketAddress(InetAddress.getByName("127.0.0.1"), 0), 0);
        servidor.createContext("/", troca -> {
            Chamada c = new Chamada();
            c.metodo = troca.getRequestMethod();
            c.caminho = troca.getRequestURI().getRawPath();
            c.query = troca.getRequestURI().getRawQuery();
            c.autorizacao = troca.getRequestHeaders().getFirst("Authorization");
            c.contentType = troca.getRequestHeaders().getFirst("Content-Type");
            c.corpo = new String(troca.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            chamadas.add(c);

            Resposta r = respostas.isEmpty() ? new Resposta(500, "") : respostas.poll();
            byte[] bytes = r.corpo.getBytes(StandardCharsets.UTF_8);
            troca.getResponseHeaders().add("Location", "/outro-lugar");
            troca.sendResponseHeaders(r.status, r.status == 204 ? -1 : bytes.length);
            if (r.status != 204) {
                try (OutputStream saida = troca.getResponseBody()) {
                    saida.write(bytes);
                }
            }
            troca.close();
        });
        servidor.start();
        url = "http://127.0.0.1:" + servidor.getAddress().getPort() + "/";
        api = new ZeroDLQ(url, CHAVE);
    }

    @AfterEach
    void descer() {
        servidor.stop(0);
    }

    private void responder(int status, String corpo) {
        respostas.add(new Resposta(status, corpo));
    }

    @Test
    void incluirFalhaEnviaPostAutenticadoSemCamposNulos() {
        responder(201, "{\"guid\":\"" + GUID + "\",\"registrado_em\":\"" + ATE + "\",\"status\":1,\"novo\":true}");
        NovaFalha falha = new NovaFalha();
        falha.tipo_origem = TipoOrigem.JOB;
        falha.origem = "job-exemplo";
        falha.id_origem = "execucao-000";
        falha.mensagem = "<linha>1</linha> ação";
        falha.erro_mensagem = "exemplo";
        falha.mensagem_base64 = false;

        FalhaIncluida r = api.incluirFalha(falha);

        assertEquals(GUID, r.guid);
        assertEquals(Status.ABERTO, r.status);
        Chamada c = chamadas.get(0);
        assertEquals("POST", c.metodo);
        assertEquals("/v1/mensagens", c.caminho);
        assertEquals("Bearer " + CHAVE, c.autorizacao);
        assertEquals("application/json", c.contentType);
        assertEquals(
                JsonParser.parseString("{\"tipo_origem\":\"job\",\"origem\":\"job-exemplo\","
                        + "\"id_origem\":\"execucao-000\",\"mensagem\":\"<linha>1</linha> ação\","
                        + "\"erro_mensagem\":\"exemplo\",\"mensagem_base64\":false}"),
                JsonParser.parseString(c.corpo));
        assertTrue(c.corpo.contains("<linha>"), "sem escape HTML, que inflaria o corpo");
    }

    @Test
    void alterarStatusEnviaPatchComStatusNumerico() {
        responder(200, "{\"guid\":\"" + GUID + "\",\"status_anterior\":1,\"status\":3}");
        StatusAlterado r = api.alterarStatus(GUID, new MudancaStatus(Status.FECHADO, "exemplo"));

        assertEquals(1, r.status_anterior);
        assertEquals("PATCH", chamadas.get(0).metodo);
        assertEquals("/v1/mensagens/" + GUID + "/status", chamadas.get(0).caminho);
        assertEquals("{\"status\":3,\"motivo\":\"exemplo\"}", chamadas.get(0).corpo);
    }

    @Test
    void guidQueMudariaOCaminhoERecusadoAntesDaRequisicao() {
        for (String guid : new String[] {null, "", "..", "a/b", "a?x=1", GUID + "\n"}) {
            assertThrows(IllegalArgumentException.class, () -> api.detalhe(guid));
            assertThrows(IllegalArgumentException.class,
                    () -> api.alterarStatus(guid, new MudancaStatus(2, "x")));
        }
        assertEquals(0, chamadas.size());
    }

    @Test
    void consultarMontaOsFiltrosCodificadosEOmiteOsVazios() {
        responder(200, "{\"itens\":[],\"proximo_cursor\":null}");
        FiltrosConsulta filtros = new FiltrosConsulta(DE, ATE);
        filtros.status = List.of(Status.ABERTO, Status.REPROCESSADO);
        filtros.limite = 10;
        filtros.grupo = "";
        filtros.id_origem = "a&b=c d";

        assertNull(api.consultar(filtros).proximo_cursor);

        List<String> pares = List.of(chamadas.get(0).query.split("&"));
        assertTrue(pares.contains("de=2000-01-01T00%3A00%3A00%2B03%3A00"), pares.toString());
        assertTrue(pares.contains("status=1%2C2"), pares.toString());
        assertTrue(pares.contains("limite=10"), pares.toString());
        assertTrue(pares.contains("id_origem=a%26b%3Dc+d"), pares.toString());
        assertEquals(5, pares.size(), "de, ate, status, limite e id_origem");
        assertNull(chamadas.get(0).contentType);
        assertEquals("", chamadas.get(0).corpo);
    }

    @Test
    void consultarTodasSegueOCursorMantendoOsFiltros() {
        responder(200, "{\"itens\":[{\"guid\":\"a\"}],\"proximo_cursor\":\"c2\"}");
        responder(200, "{\"itens\":[],\"proximo_cursor\":\"c3\"}");
        responder(200, "{\"itens\":[{\"guid\":\"b\"}],\"proximo_cursor\":null}");
        FiltrosConsulta filtros = new FiltrosConsulta(DE, ATE);
        filtros.status = List.of(Status.ABERTO);

        List<String> guids = new ArrayList<>();
        for (Falha falha : api.consultarTodas(filtros)) {
            guids.add(falha.guid);
        }

        assertEquals(List.of("a", "b"), guids);
        assertEquals(3, chamadas.size());
        assertFalse(chamadas.get(0).query.contains("cursor"));
        assertTrue(chamadas.get(2).query.contains("cursor=c3"));
        assertTrue(chamadas.get(2).query.contains("status=1"));
        assertNull(filtros.cursor, "os filtros de quem chamou não mudam");
    }

    @Test
    void detalheAgrupadasESistemasUsamOsCaminhosDoContrato() {
        responder(200, "{\"guid\":\"" + GUID + "\",\"offset_origem\":5000000000,\"headers\":{\"a\":\"b\"},"
                + "\"historico\":[{\"status_anterior\":null,\"status_novo\":1}]}");
        responder(200, "{\"grupos\":[{\"total\":2,\"por_status\":{\"1\":2}}]}");
        responder(200, "{\"sistemas\":[{\"sistema\":\"exemplo\",\"ultimo_contato_em\":null}]}");

        FalhaDetalhe detalhe = api.detalhe(GUID);
        List<Grupo> grupos = api.agrupadas(new FiltrosComuns(DE, ATE));
        List<Sistema> sistemas = api.sistemas();

        assertEquals(5_000_000_000L, detalhe.offset_origem);
        assertEquals("b", detalhe.headers.get("a"));
        assertNull(detalhe.historico.get(0).status_anterior);
        assertEquals(2L, grupos.get(0).por_status.get("1"));
        assertEquals("exemplo", sistemas.get(0).sistema);
        assertEquals(
                List.of("/v1/mensagens/" + GUID, "/v1/falhas-agrupadas", "/v1/sistemas"),
                chamadas.stream().map(c -> c.caminho).collect(Collectors.toList()));
    }

    private static String resumoJson(String intervalo, String calculadoEm) {
        return "{\"intervalo\":\"" + intervalo + "\",\"de\":\"2000-01-01T00:00:00Z\",\"ate\":\"2000-01-02T00:00:00Z\","
                + "\"serie\":[{\"inicio\":\"2000-01-01T00:00:00Z\",\"total\":3},{\"inicio\":\"2000-01-01T01:00:00Z\",\"total\":0}],"
                + "\"total\":3,\"total_anterior\":5000000000,"
                + "\"por_sistema\":[{\"sistema\":\"sistema-exemplo\",\"total\":3}],"
                + "\"por_classe\":[{\"erro_classe\":\"sem classe\",\"total\":3}],"
                + "\"por_tipo\":[{\"tipo_origem\":\"job\",\"total\":3}],"
                + "\"abertas\":{\"calculado_em\":" + calculadoEm + ",\"total\":4,\"sem_responsavel\":1,"
                + "\"por_idade\":[{\"faixa\":\"1h\",\"s1\":1,\"s2\":0},{\"faixa\":\"24h\",\"s1\":0,\"s2\":1},"
                + "{\"faixa\":\"7d\",\"s1\":1,\"s2\":0},{\"faixa\":\"mais\",\"s1\":0,\"s2\":1}]}}";
    }

    @Test
    void resumoLeTodosOsCamposEAceitaCalculadoEmNuloOuPreenchido() {
        responder(200, resumoJson("minuto", "null"));
        responder(200, resumoJson("hora", "\"2000-01-02T00:00:00Z\""));
        responder(200, resumoJson("dia", "null"));

        Resumo r = api.resumo(new FiltrosResumo(DE, ATE));

        assertEquals("minuto", r.intervalo);
        assertEquals("2000-01-01T00:00:00Z", r.de);
        assertEquals(2, r.serie.size());
        assertEquals(0L, r.serie.get(1).total);
        assertEquals(5_000_000_000L, r.total_anterior);
        assertEquals("sistema-exemplo", r.por_sistema.get(0).sistema);
        assertEquals("sem classe", r.por_classe.get(0).erro_classe);
        assertEquals("job", r.por_tipo.get(0).tipo_origem);
        assertNull(r.abertas.calculado_em);
        assertEquals(1L, r.abertas.sem_responsavel);
        assertEquals(4, r.abertas.por_idade.size());
        assertEquals("mais", r.abertas.por_idade.get(3).faixa);
        assertEquals(1L, r.abertas.por_idade.get(3).s2);

        assertEquals("2000-01-02T00:00:00Z", api.resumo(new FiltrosResumo(DE, ATE)).abertas.calculado_em);
        assertEquals("dia", api.resumo(new FiltrosResumo(DE, ATE)).intervalo);
        assertEquals("GET", chamadas.get(0).metodo);
        assertEquals("/v1/resumo", chamadas.get(0).caminho);
        assertEquals("Bearer " + CHAVE, chamadas.get(0).autorizacao);
    }

    @Test
    void resumoEnviaSistemaETipoOrigemESoEles() {
        responder(200, resumoJson("hora", "null"));
        FiltrosResumo filtros = new FiltrosResumo(DE, ATE);
        filtros.sistema = "sistema exemplo";
        filtros.tipo_origem = TipoOrigem.JOB;

        api.resumo(filtros);

        List<String> pares = List.of(chamadas.get(0).query.split("&"));
        assertTrue(pares.contains("de=2000-01-01T00%3A00%3A00%2B03%3A00"), pares.toString());
        assertTrue(pares.contains("sistema=sistema+exemplo"), pares.toString());
        assertTrue(pares.contains("tipo_origem=job"), pares.toString());
        assertEquals(4, pares.size(), "de, ate, sistema e tipo_origem");
        assertFalse(chamadas.get(0).query.contains("status"));
        assertFalse(chamadas.get(0).query.contains("limite"));

        responder(200, resumoJson("hora", "null"));
        api.resumo(new FiltrosResumo(DE, ATE));
        assertEquals(2, List.of(chamadas.get(1).query.split("&")).size(), "sem filtros opcionais: só de e ate");
    }

    @Test
    void resumoConsultaPesadaEValidacaoViramZeroDLQExceptionSemRepetir() {
        responder(503, "{\"erro\":\"consulta_pesada\",\"mensagem\":\"Reduza o período.\"}");
        ZeroDLQException e = assertThrows(ZeroDLQException.class, () -> api.resumo(new FiltrosResumo(DE, ATE)));
        assertEquals(503, e.status());
        assertEquals("consulta_pesada", e.erro());
        assertEquals("Reduza o período.", e.mensagem());
        assertEquals(1, chamadas.size(), "sem repetição automática");

        responder(400, "{\"erro\":\"validacao\",\"mensagem\":\"Campos inválidos.\","
                + "\"campos\":[{\"campo\":\"limite\",\"problema\":\"parâmetro desconhecido\"}]}");
        e = assertThrows(ZeroDLQException.class, () -> api.resumo(new FiltrosResumo(DE, ATE)));
        assertEquals(400, e.status());
        assertEquals("validacao", e.erro());
        assertEquals("limite", e.campos().get(0).campo);
    }

    @Test
    void resumoSemSerieOuAbertasEForaDoContrato() {
        responder(200, "{\"intervalo\":\"hora\"}");
        ZeroDLQException e = assertThrows(ZeroDLQException.class, () -> api.resumo(new FiltrosResumo(DE, ATE)));
        assertEquals("interno", e.erro());
    }

    @Test
    void batimentoNaoEnviaCorpoEAceita204() {
        responder(204, "");
        api.batimento();
        assertEquals("POST", chamadas.get(0).metodo);
        assertEquals("/v1/batimento", chamadas.get(0).caminho);
        assertEquals("", chamadas.get(0).corpo);
        assertNull(chamadas.get(0).contentType);
    }

    @Test
    void erroDaApiViraZeroDLQExceptionComOsCampos() {
        responder(400, "{\"erro\":\"validacao\",\"mensagem\":\"Campos inválidos.\","
                + "\"campos\":[{\"campo\":\"particao\",\"problema\":\"obrigatório\"}]}");
        ZeroDLQException e = assertThrows(ZeroDLQException.class, () -> api.incluirFalha(new NovaFalha()));

        assertEquals(400, e.status());
        assertEquals("validacao", e.erro());
        assertEquals("Campos inválidos.", e.mensagem());
        assertEquals("particao", e.campos().get(0).campo);
        assertEquals("obrigatório", e.campos().get(0).problema);
        assertFalse(e.toString().contains(CHAVE));
    }

    @Test
    void respostaForaDoContratoViraErroInterno() {
        String[][] casos = {
            {"502", "<html>bad gateway</html>"},
            {"200", "<html>login</html>"},
            {"200", "ok"},
            {"200", ""},
            {"500", "{\"erro\":{},\"campos\":\"x\"}"},
            {"200", "{}"},
            {"200", "{\"sistemas\":[1]}"},
        };
        for (String[] caso : casos) {
            responder(Integer.parseInt(caso[0]), caso[1]);
            ZeroDLQException e = assertThrows(ZeroDLQException.class, () -> api.sistemas(), caso[1]);
            assertEquals(Integer.parseInt(caso[0]), e.status(), caso[1]);
            assertEquals("interno", e.erro(), caso[1]);
            assertTrue(e.campos().isEmpty(), caso[1]);
        }
    }

    @Test
    void redirecionamentoNaoESeguido() {
        for (int status : new int[] {301, 302, 303, 307, 308}) {
            chamadas.clear();
            responder(status, "");
            ZeroDLQException e = assertThrows(ZeroDLQException.class, () -> api.sistemas());
            assertEquals(status, e.status());
            assertEquals(1, chamadas.size(), "o destino do " + status + " não pode ser chamado");
        }
    }

    @Test
    void timeoutValeTambemParaOCorpoParado() {
        // Cabeçalhos chegam, o corpo nunca.
        servidor.removeContext("/");
        servidor.createContext("/", troca -> {
            troca.sendResponseHeaders(200, 100);
            troca.getResponseBody().flush();
        });
        ZeroDLQ curto = new ZeroDLQ(url, CHAVE, Duration.ofMillis(500));

        UncheckedIOException e = assertThrows(UncheckedIOException.class, curto::sistemas);
        assertInstanceOf(HttpTimeoutException.class, e.getCause());
    }

    @Test
    void soAceitaHttpsOuHttpLocal() {
        for (String boa : new String[] {"https://zerodlq.exemplo.invalid", "https://zerodlq.exemplo.invalid/base/",
                "http://localhost:8000", "http://127.0.0.1", "http://[::1]:8000"}) {
            new ZeroDLQ(boa, CHAVE);
        }
        for (String ruim : new String[] {null, "", "zerodlq.exemplo.invalid", "http://zerodlq.exemplo.invalid",
                "http://localhost.exemplo.invalid", "http://localhost@exemplo.invalid", "ftp://localhost",
                "https://usuario@exemplo.invalid", "https://exemplo.invalid?a=1", "https://exemplo.invalid#a",
                "https:///caminho", CHAVE, "a b " + CHAVE}) {
            IllegalArgumentException e =
                    assertThrows(IllegalArgumentException.class, () -> new ZeroDLQ(ruim, CHAVE), ruim);
            assertFalse(e.getMessage().contains(CHAVE));
            assertNull(e.getCause());
        }
    }

    @Test
    void aChaveNaoAparece() {
        assertFalse(api.toString().contains(CHAVE));
        for (String ruim : new String[] {null, "", CHAVE + "\n", CHAVE + " x", CHAVE + "é"}) {
            IllegalArgumentException e =
                    assertThrows(IllegalArgumentException.class, () -> new ZeroDLQ(url, ruim));
            assertFalse(e.getMessage().contains(CHAVE));
        }
    }
}
