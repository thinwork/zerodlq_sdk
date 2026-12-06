<?php

declare(strict_types=1);

namespace ZeroDLQ;

/**
 * Cliente da API v1 do ZeroDLQ. Contrato: openapi.yaml na raiz do repositório.
 * Uso apenas no servidor: a chave nunca pode chegar ao navegador.
 *
 * Falha da API sai como ZeroDLQException; rede, TLS e timeout, como TransporteException.
 */
final class ZeroDLQ
{
    // Fora das propriedades da instância: a chave não aparece em var_dump, print_r,
    // var_export, (array), json_encode nem serialize do cliente.
    private static ?\WeakMap $chaves = null;

    private readonly string $url;
    private readonly int $timeoutMs;
    private readonly \Closure $transporte;

    /**
     * @param string $url Endereço da instalação, por exemplo https://zerodlq.exemplo.invalid
     * @param string $chave Chave zdlq_... do sistema. Leia de variável de ambiente ou cofre.
     * @param int $timeoutMs Tempo máximo por requisição.
     * @param ?callable $transporte Substitui o cURL (testes): recebe o array de opções CURLOPT_*
     *                              e devolve [status HTTP, corpo].
     */
    public function __construct(
        string $url,
        #[\SensitiveParameter] string $chave,
        int $timeoutMs = 10_000,
        ?callable $transporte = null,
    ) {
        // Regex em vez de parse_url: sem usuário@, barra invertida, query ou fragmento,
        // que fariam o PHP e o cURL enxergarem servidores diferentes.
        $segura = '~^(?:https://[^/\\\\?#@\s]+|http://(?:localhost|127\.0\.0\.1|\[::1\])(?::\d+)?)(?:/[^\\\\?#\s]*)?$~iD';
        if (preg_match($segura, $url) !== 1) {
            throw new \InvalidArgumentException(
                'ZeroDLQ: a url precisa ser https:// (http:// só para localhost, 127.0.0.1 e [::1])'
            );
        }
        if (preg_match('/^zdlq_[\x21-\x7E]+$/D', $chave) !== 1) {
            throw new \InvalidArgumentException('ZeroDLQ: informe a chave zdlq_ do sistema');
        }
        if ($timeoutMs < 1) {
            throw new \InvalidArgumentException('ZeroDLQ: timeoutMs deve ser maior que zero');
        }
        $this->url = rtrim($url, '/');
        $this->timeoutMs = $timeoutMs;
        $this->transporte = $transporte === null ? self::enviar(...) : $transporte(...);
        self::$chaves ??= new \WeakMap();
        self::$chaves[$this] = $chave;
    }

    private function __clone()
    {
    }

    /**
     * Não é repetida automaticamente: a API aceita duplicata.
     *
     * @param array $falha Campos de NovaFalha do contrato (tipo_origem, origem, mensagem, ...).
     * @return array{guid: string, registrado_em: string, status: int}
     */
    public function incluirFalha(array $falha): array
    {
        // Em PHP, array vazio viraria [] no JSON; o contrato pede objeto.
        if (isset($falha['headers'])) {
            $falha['headers'] = (object) $falha['headers'];
        }
        return $this->requisitar('POST', '/v1/mensagens', $falha);
    }

    /**
     * @param array{status: int, motivo: string, usuario?: string} $mudanca
     * @return array{guid: string, status_anterior: int, status: int, alterado_em: string}
     */
    public function alterarStatus(string $guid, array $mudanca): array
    {
        return $this->requisitar('PATCH', '/v1/mensagens/' . self::segmento($guid) . '/status', $mudanca);
    }

    /**
     * Uma página. Para percorrer todas, use consultarTodas.
     *
     * @param array $filtros de e ate (obrigatórios), status (lista), limite, cursor etc.
     * @return array{itens: list<array>, proximo_cursor: ?string}
     */
    public function consultar(array $filtros): array
    {
        return $this->requisitar('GET', '/v1/mensagens' . self::query($filtros));
    }

    /** @return \Generator<int, array> Falhas de todas as páginas. */
    public function consultarTodas(array $filtros): \Generator
    {
        do {
            $pagina = $this->consultar($filtros);
            foreach ($pagina['itens'] as $falha) {
                yield $falha;
            }
            $filtros['cursor'] = $pagina['proximo_cursor'] ?? null;
        } while (($filtros['cursor'] ?? '') !== '');
    }

    /** @return array Falha com chave, mensagem, headers, stack_trace e historico. */
    public function detalhe(string $guid): array
    {
        return $this->requisitar('GET', '/v1/mensagens/' . self::segmento($guid));
    }

    /** @return list<array> Grupos de falhas por causa. */
    public function agrupadas(array $filtros): array
    {
        return $this->requisitar('GET', '/v1/falhas-agrupadas' . self::query($filtros), lista: 'grupos');
    }

    /**
     * Totais, série de chegadas e situação das falhas abertas. Só de, ate, sistema e tipo_origem
     * vão na consulta: status e limite não existem nesta rota. Não é repetida: a API pode responder
     * consulta_pesada (503); reduza o período ou filtre um sistema.
     *
     * @param array{de: string, ate: string, sistema?: string, tipo_origem?: string} $filtros
     * @return array{
     *     intervalo: string, de: string, ate: string, serie: list<array{inicio: string, total: int}>,
     *     total: int, total_anterior: int,
     *     por_sistema: list<array{sistema: string, total: int}>,
     *     por_classe: list<array{erro_classe: string, total: int}>,
     *     por_tipo: list<array{tipo_origem: string, total: int}>,
     *     abertas: array{calculado_em: ?string, total: int, sem_responsavel: int, por_idade: list<array{faixa: string, s1: int, s2: int}>}
     * }
     */
    public function resumo(array $filtros): array
    {
        $permitidos = array_intersect_key($filtros, array_flip(['de', 'ate', 'sistema', 'tipo_origem']));
        return $this->requisitar('GET', '/v1/resumo' . self::query($permitidos));
    }

    public function batimento(): void
    {
        $this->requisitar('POST', '/v1/batimento');
    }

    /** @return list<array{sistema: string, ultimo_contato_em: ?string}> */
    public function sistemas(): array
    {
        return $this->requisitar('GET', '/v1/sistemas', lista: 'sistemas');
    }

    private function requisitar(string $metodo, string $caminho, ?array $corpo = null, ?string $lista = null): array
    {
        // "Expect:" vazio evita a ida e volta extra do 100-continue em corpos grandes.
        $headers = ['Authorization: Bearer ' . self::$chaves[$this], 'Accept: application/json', 'Expect:'];
        $opcoes = [
            CURLOPT_URL => $this->url . $caminho,
            CURLOPT_CUSTOMREQUEST => $metodo,
            CURLOPT_RETURNTRANSFER => true,
            // A chave vai no cabeçalho: redirecionamento não é seguido.
            CURLOPT_FOLLOWLOCATION => false,
            CURLOPT_PROTOCOLS => CURLPROTO_HTTPS | CURLPROTO_HTTP,
            CURLOPT_SSL_VERIFYPEER => true,
            CURLOPT_SSL_VERIFYHOST => 2,
            CURLOPT_TIMEOUT_MS => $this->timeoutMs,
            CURLOPT_NOSIGNAL => true,
        ];
        // http:// só chega aqui para a própria máquina: um proxy do ambiente levaria a chave para fora.
        if (stripos($this->url, 'http://') === 0) {
            $opcoes[CURLOPT_PROXY] = '';
        }
        if ($corpo !== null) {
            $headers[] = 'Content-Type: application/json';
            $opcoes[CURLOPT_POSTFIELDS] = json_encode(
                $corpo,
                JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE,
            );
        } elseif ($metodo === 'POST') {
            $headers[] = 'Content-Length: 0';
        }
        $opcoes[CURLOPT_HTTPHEADER] = $headers;

        [$status, $texto] = ($this->transporte)($opcoes);

        if ($status === 204) {
            return [];
        }
        $json = json_decode($texto, true); // null quando não é JSON (proxy, página de erro)
        $ok = $status >= 200 && $status < 300;
        $resultado = $lista === null ? $json : ($json[$lista] ?? null);
        if ($ok && is_array($resultado)) {
            return $resultado;
        }
        $erro = !$ok && is_array($json) ? $json : [];
        throw new ZeroDLQException(
            $status,
            is_string($erro['erro'] ?? null) ? $erro['erro'] : 'interno',
            is_string($erro['mensagem'] ?? null) ? $erro['mensagem'] : "Resposta inesperada (HTTP $status)",
            is_array($erro['campos'] ?? null) ? $erro['campos'] : [],
        );
    }

    /** @return array{int, string} */
    private static function enviar(#[\SensitiveParameter] array $opcoes): array
    {
        $curl = curl_init();
        // Opção recusada interrompe o array: sem esta checagem, as seguintes seriam ignoradas.
        $texto = curl_setopt_array($curl, $opcoes) ? curl_exec($curl) : false;
        if ($texto === false) {
            throw new TransporteException('ZeroDLQ: ' . curl_error($curl), curl_errno($curl));
        }
        return [curl_getinfo($curl, CURLINFO_RESPONSE_CODE), $texto];
    }

    // Impede que um valor vindo de fora mude o caminho da requisição.
    private static function segmento(string $guid): string
    {
        if (preg_match('/^[0-9a-fA-F-]+$/D', $guid) !== 1) {
            throw new \InvalidArgumentException('ZeroDLQ: guid inválido');
        }
        return $guid;
    }

    private static function query(array $filtros): string
    {
        $parametros = [];
        foreach ($filtros as $nome => $valor) {
            // O contrato pede status=1,2, não status[0]=1.
            $texto = is_array($valor) ? implode(',', $valor) : (string) $valor;
            if ($texto !== '') {
                $parametros[$nome] = $texto;
            }
        }
        return '?' . http_build_query($parametros, '', '&', PHP_QUERY_RFC3986);
    }
}
