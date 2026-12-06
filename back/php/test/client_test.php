<?php

// Testes sem rede e sem dependências: php test/client_test.php
declare(strict_types=1);

use ZeroDLQ\Status;
use ZeroDLQ\TransporteException;
use ZeroDLQ\ZeroDLQ;
use ZeroDLQ\ZeroDLQException;

error_reporting(E_ALL);
set_error_handler(function (int $nivel, string $texto, string $arquivo, int $linha): never {
    throw new ErrorException($texto, 0, $nivel, $arquivo, $linha);
});
foreach (['Status', 'TransporteException', 'ZeroDLQException', 'ZeroDLQ'] as $classe) {
    require __DIR__ . "/../src/$classe.php";
}

const CHAVE = 'zdlq_xxxxxxxx';
const GUID = '00000000-0000-0000-0000-000000000000';
const PERIODO = ['de' => '2000-01-01T00:00:00Z', 'ate' => '2000-01-02T00:00:00Z'];

// assert() pode ser desligado no php.ini; estas funções não.
function igual(mixed $esperado, mixed $obtido): void
{
    if ($esperado !== $obtido) {
        throw new Exception('esperado ' . var_export($esperado, true) . ', veio ' . var_export($obtido, true));
    }
}

function lanca(string $classe, callable $acao): Throwable
{
    try {
        $acao();
    } catch (Throwable $e) {
        if ($e instanceof $classe) {
            return $e;
        }
        throw $e;
    }
    throw new Exception("deveria lançar $classe");
}

/** Cliente com transporte falso: cada resposta é [status, corpo]; $chamadas recebe as opções do cURL. */
function cliente(?array &$chamadas, array ...$respostas): ZeroDLQ
{
    $chamadas = [];
    return new ZeroDLQ('https://api.exemplo.invalid/', CHAVE, transporte: function (array $opcoes) use (&$chamadas, &$respostas): array {
        $chamadas[] = $opcoes;
        [$status, $corpo] = array_shift($respostas) + [1 => ''];
        return [$status, is_string($corpo) ? $corpo : json_encode($corpo)];
    });
}

function parametros(array $opcoes): array
{
    parse_str(parse_url($opcoes[CURLOPT_URL], PHP_URL_QUERY), $busca);
    return $busca;
}

$testes = [];

$testes['incluirFalha envia POST autenticado com o corpo'] = function (): void {
    $api = cliente($chamadas, [201, ['guid' => GUID, 'registrado_em' => PERIODO['de'], 'status' => 1]]);
    $falha = ['tipo_origem' => 'job', 'origem' => 'job-exemplo', 'id_origem' => 'execucao-000', 'mensagem' => 'linha 1', 'erro_mensagem' => 'exemplo'];

    igual(GUID, $api->incluirFalha($falha)['guid']);
    $o = $chamadas[0];
    igual('https://api.exemplo.invalid/v1/mensagens', $o[CURLOPT_URL]);
    igual('POST', $o[CURLOPT_CUSTOMREQUEST]);
    igual(true, in_array('Authorization: Bearer ' . CHAVE, $o[CURLOPT_HTTPHEADER], true));
    igual(true, in_array('Content-Type: application/json', $o[CURLOPT_HTTPHEADER], true));
    igual($falha, json_decode($o[CURLOPT_POSTFIELDS], true));
};

$testes['redirecionamento desligado, certificado verificado, timeout padrão'] = function (): void {
    $api = cliente($chamadas, [204]);
    $api->batimento();
    $o = $chamadas[0];
    igual(false, $o[CURLOPT_FOLLOWLOCATION]);
    igual(true, $o[CURLOPT_SSL_VERIFYPEER]);
    igual(2, $o[CURLOPT_SSL_VERIFYHOST]);
    igual(CURLPROTO_HTTPS | CURLPROTO_HTTP, $o[CURLOPT_PROTOCOLS]);
    igual(10_000, $o[CURLOPT_TIMEOUT_MS]);
    igual(false, isset($o[CURLOPT_PROXY]));
};

$testes['headers vazio vai como objeto'] = function (): void {
    $api = cliente($chamadas, [201, ['guid' => GUID]]);
    $api->incluirFalha(['headers' => []]);
    igual('{"headers":{}}', $chamadas[0][CURLOPT_POSTFIELDS]);
};

$testes['alterarStatus envia PATCH no caminho do guid'] = function (): void {
    $api = cliente($chamadas, [200, ['guid' => GUID]]);
    $api->alterarStatus(GUID, ['status' => Status::FECHADO, 'motivo' => 'exemplo']);
    igual('https://api.exemplo.invalid/v1/mensagens/' . GUID . '/status', $chamadas[0][CURLOPT_URL]);
    igual('PATCH', $chamadas[0][CURLOPT_CUSTOMREQUEST]);
};

$testes['guid que mudaria o caminho é recusado antes da requisição'] = function (): void {
    $api = cliente($chamadas);
    foreach (['', '..', 'a/b', 'a?x=1', "a\n"] as $guid) {
        lanca(InvalidArgumentException::class, fn () => $api->detalhe($guid));
        lanca(InvalidArgumentException::class, fn () => $api->alterarStatus($guid, ['status' => 2, 'motivo' => 'x']));
    }
    igual([], $chamadas);
};

$testes['consultar monta os filtros e omite os vazios'] = function (): void {
    $api = cliente($chamadas, [200, ['itens' => [], 'proximo_cursor' => null]]);
    $api->consultar(PERIODO + ['status' => [1, 2], 'limite' => 10, 'origem' => null, 'grupo' => '', 'id_origem' => '0']);
    igual(PERIODO + ['status' => '1,2', 'limite' => '10', 'id_origem' => '0'], parametros($chamadas[0]));
    igual(false, isset($chamadas[0][CURLOPT_POSTFIELDS]));
};

$testes['consultarTodas segue o cursor mantendo os filtros'] = function (): void {
    $api = cliente(
        $chamadas,
        [200, ['itens' => [['guid' => 'a']], 'proximo_cursor' => 'c2']],
        [200, ['itens' => [['guid' => 'b']], 'proximo_cursor' => null]],
    );
    $guids = array_column(iterator_to_array($api->consultarTodas(PERIODO + ['status' => [1]])), 'guid');
    igual(['a', 'b'], $guids);
    igual('c2', parametros($chamadas[1])['cursor']);
    igual('1', parametros($chamadas[1])['status']);
};

$testes['detalhe, agrupadas e sistemas usam os caminhos do contrato'] = function (): void {
    $api = cliente($chamadas, [200, ['guid' => GUID]], [200, ['grupos' => []]], [200, ['sistemas' => []]]);
    $api->detalhe(GUID);
    igual([], $api->agrupadas(PERIODO));
    igual([], $api->sistemas());
    igual(
        ['/v1/mensagens/' . GUID, '/v1/falhas-agrupadas', '/v1/sistemas'],
        array_map(fn (array $o) => parse_url($o[CURLOPT_URL], PHP_URL_PATH), $chamadas),
    );
};

const RESUMO = [
    'intervalo' => 'hora',
    'de' => '2000-01-01T00:00:00Z',
    'ate' => '2000-01-02T00:00:00Z',
    'serie' => [['inicio' => '2000-01-01T00:00:00Z', 'total' => 3], ['inicio' => '2000-01-01T01:00:00Z', 'total' => 0]],
    'total' => 3,
    'total_anterior' => 5,
    'por_sistema' => [['sistema' => 'sistema-exemplo', 'total' => 3]],
    'por_classe' => [['erro_classe' => 'sem classe', 'total' => 3]],
    'por_tipo' => [['tipo_origem' => 'job', 'total' => 3]],
    'abertas' => [
        'calculado_em' => null,
        'total' => 2,
        'sem_responsavel' => 1,
        'por_idade' => [
            ['faixa' => '1h', 's1' => 1, 's2' => 0],
            ['faixa' => '24h', 's1' => 0, 's2' => 1],
            ['faixa' => '7d', 's1' => 0, 's2' => 0],
            ['faixa' => 'mais', 's1' => 0, 's2' => 0],
        ],
    ],
];

$testes['resumo usa GET em /v1/resumo e devolve o corpo'] = function (): void {
    $api = cliente($chamadas, [200, RESUMO]);
    igual(RESUMO, $api->resumo(PERIODO));
    $o = $chamadas[0];
    igual('GET', $o[CURLOPT_CUSTOMREQUEST]);
    igual('/v1/resumo', parse_url($o[CURLOPT_URL], PHP_URL_PATH));
    igual(false, isset($o[CURLOPT_POSTFIELDS]));
    igual(true, in_array('Authorization: Bearer ' . CHAVE, $o[CURLOPT_HTTPHEADER], true));
};

$testes['resumo: abertas.calculado_em nulo ou preenchido'] = function (): void {
    $preenchido = RESUMO;
    $preenchido['abertas']['calculado_em'] = '2000-01-02T00:00:30Z';
    $api = cliente($chamadas, [200, RESUMO], [200, $preenchido]);
    igual(null, $api->resumo(PERIODO)['abertas']['calculado_em']);
    igual('2000-01-02T00:00:30Z', $api->resumo(PERIODO)['abertas']['calculado_em']);
};

$testes['resumo: intervalo minuto, hora e dia chegam como a API manda'] = function (): void {
    $api = cliente($chamadas, ...array_map(fn (string $i) => [200, ['intervalo' => $i] + RESUMO], ['minuto', 'hora', 'dia']));
    igual(['minuto', 'hora', 'dia'], [$api->resumo(PERIODO)['intervalo'], $api->resumo(PERIODO)['intervalo'], $api->resumo(PERIODO)['intervalo']]);
};

$testes['resumo: sistema e tipo_origem vão na query'] = function (): void {
    $api = cliente($chamadas, [200, RESUMO]);
    $api->resumo(PERIODO + ['sistema' => 'sistema-exemplo', 'tipo_origem' => 'job']);
    igual(PERIODO + ['sistema' => 'sistema-exemplo', 'tipo_origem' => 'job'], parametros($chamadas[0]));
};

$testes['resumo: status, limite e cursor não vão na query'] = function (): void {
    $api = cliente($chamadas, [200, RESUMO]);
    $api->resumo(PERIODO + ['status' => [1], 'limite' => 10, 'cursor' => 'c']);
    igual(PERIODO, parametros($chamadas[0]));
};

$testes['resumo: 503 consulta_pesada vira ZeroDLQException, sem repetir'] = function (): void {
    $api = cliente($chamadas, [503, ['erro' => 'consulta_pesada', 'mensagem' => 'Período grande demais.']]);
    $e = lanca(ZeroDLQException::class, fn () => $api->resumo(PERIODO));
    igual(503, $e->status);
    igual('consulta_pesada', $e->erro);
    igual('Período grande demais.', $e->getMessage());
    igual(1, count($chamadas));
};

$testes['resumo: 400 vira ZeroDLQException com os campos'] = function (): void {
    $campos = [['campo' => 'limite', 'problema' => 'parâmetro desconhecido']];
    $api = cliente($chamadas, [400, ['erro' => 'validacao', 'mensagem' => 'Campos inválidos.', 'campos' => $campos]]);
    $e = lanca(ZeroDLQException::class, fn () => $api->resumo(PERIODO));
    igual(400, $e->status);
    igual('validacao', $e->erro);
    igual($campos, $e->campos);
};

$testes['batimento não envia corpo e aceita 204'] = function (): void {
    $api = cliente($chamadas, [204]);
    $api->batimento();
    igual(false, isset($chamadas[0][CURLOPT_POSTFIELDS]));
    igual([], preg_grep('/^Content-Type:/i', $chamadas[0][CURLOPT_HTTPHEADER]));
    igual(true, in_array('Content-Length: 0', $chamadas[0][CURLOPT_HTTPHEADER], true));
};

$testes['erro da API vira ZeroDLQException com os campos'] = function (): void {
    $campos = [['campo' => 'particao', 'problema' => 'obrigatório']];
    $api = cliente($chamadas, [400, ['erro' => 'validacao', 'mensagem' => 'Campos inválidos.', 'campos' => $campos]]);
    $e = lanca(ZeroDLQException::class, fn () => $api->incluirFalha(['tipo_origem' => 'kafka']));
    igual(400, $e->status);
    igual('validacao', $e->erro);
    igual('Campos inválidos.', $e->getMessage());
    igual($campos, $e->campos);
};

$testes['resposta inesperada e redirecionamento viram erro interno'] = function (): void {
    $respostas = [[502, '<html>bad gateway</html>'], [200, '<html>login</html>'], [200, ['outra' => 1]], [301, ''], [302, ['sistemas' => []]]];
    $api = cliente($chamadas, ...$respostas);
    foreach ($respostas as [$status]) {
        $e = lanca(ZeroDLQException::class, fn () => $api->sistemas());
        igual($status, $e->status);
        igual('interno', $e->erro);
    }
    igual(count($respostas), count($chamadas));
};

$testes['só https, ou http para a própria máquina'] = function (): void {
    foreach (['https://zerodlq.exemplo.invalid', 'https://zerodlq.exemplo.invalid:8443/base/', 'http://localhost', 'http://127.0.0.1:8080', 'http://[::1]:8080/'] as $url) {
        new ZeroDLQ($url, CHAVE);
    }
    $recusadas = [
        '', 'zerodlq.exemplo.invalid', 'ftp://zerodlq.exemplo.invalid', 'http://zerodlq.exemplo.invalid',
        'http://localhost.exemplo.invalid', 'http://127.0.0.1.exemplo.invalid', 'http://localhost@exemplo.invalid',
        'http://localhost:80@exemplo.invalid', 'http://exemplo.invalid\\@localhost', 'https://usuario@exemplo.invalid',
        'https://exemplo.invalid?x=1', 'https://exemplo.invalid#x', "https://exemplo.invalid\n",
    ];
    foreach ($recusadas as $url) {
        lanca(InvalidArgumentException::class, fn () => new ZeroDLQ($url, CHAVE));
    }
};

$testes['http local ignora proxy do ambiente'] = function (): void {
    $opcoes = [];
    $api = new ZeroDLQ('http://localhost:8080', CHAVE, transporte: function (array $o) use (&$opcoes): array {
        $opcoes = $o;
        return [204, ''];
    });
    $api->batimento();
    igual('', $opcoes[CURLOPT_PROXY]);
};

$testes['chave com espaço, quebra de linha ou controle é recusada sem aparecer na mensagem'] = function (): void {
    $recusadas = [
        '', 'aaa.bbb.ccc', 'zdlq_', ' zdlq_segredo', 'zdlq_segredo ', 'zdlq_seg redo', "zdlq_segredo\t", "zdlq_segredo\n",
        "zdlq_segredo\r\nX-Outro: 1", "zdlq_seg\0redo", "zdlq_seg\x1Bredo", "zdlq_seg\x7Fredo",
    ];
    foreach ($recusadas as $chave) {
        $e = lanca(InvalidArgumentException::class, fn () => new ZeroDLQ('https://exemplo.invalid', $chave));
        igual('ZeroDLQ: informe a chave zdlq_ do sistema', $e->getMessage());
    }
};

$testes['a chave não aparece ao imprimir o cliente nem no stack trace'] = function (): void {
    $api = new ZeroDLQ('https://exemplo.invalid', CHAVE);
    ob_start();
    var_dump($api);
    var_export($api);
    print_r($api);
    print_r((array) $api);
    echo json_encode($api);
    igual(false, str_contains(ob_get_clean(), 'zdlq_'));

    ini_set('zend.exception_ignore_args', '0');
    $e = lanca(InvalidArgumentException::class, fn () => new ZeroDLQ('http://exemplo.invalid', CHAVE));
    igual(false, str_contains(print_r($e->getTrace(), true) . $e, 'zdlq_'));
};

$testes['falha do cURL real não leva a chave no stack trace'] = function (): void {
    ini_set('zend.exception_ignore_args', '0');
    // Porta fechada na própria máquina: nada sai para a rede.
    $api = new ZeroDLQ('http://127.0.0.1:1', CHAVE, 500);
    $e = lanca(TransporteException::class, fn () => $api->sistemas());
    $enviar = array_values(array_filter($e->getTrace(), fn (array $q) => $q['function'] === 'enviar'));
    igual(true, $enviar[0]['args'][0] instanceof SensitiveParameterValue);
    igual(false, str_contains(print_r($e->getTrace(), true) . $e, 'zdlq_'));
};

$falhas = 0;
foreach ($testes as $nome => $teste) {
    try {
        $teste();
        echo "ok    $nome\n";
    } catch (Throwable $e) {
        $falhas++;
        echo "FALHA $nome\n      {$e->getMessage()} ({$e->getFile()}:{$e->getLine()})\n";
    }
}
printf("\n%d testes, %d falhas, PHP %s\n", count($testes), $falhas, PHP_VERSION);
exit($falhas > 0 ? 1 : 0);
