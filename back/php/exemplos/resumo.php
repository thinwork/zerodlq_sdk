<?php

// Resumo dos últimos 7 dias: total, comparação com o período anterior e falhas abertas.
declare(strict_types=1);

use ZeroDLQ\ZeroDLQException;

$zerodlq = require __DIR__ . '/_cliente.php';

try {
    $resumo = $zerodlq->resumo(periodo(7));
} catch (ZeroDLQException $e) {
    if ($e->erro === 'consulta_pesada') { // período grande demais: reduza o período ou filtre um sistema
        exit($e->getMessage() . PHP_EOL);
    }
    throw $e;
}

echo $resumo['total'], ' falhas (período anterior: ', $resumo['total_anterior'], '), série por ', $resumo['intervalo'], PHP_EOL;
foreach ($resumo['por_sistema'] as $item) {
    echo $item['sistema'], ' ', $item['total'], PHP_EOL;
}
$abertas = $resumo['abertas'];
echo 'abertas: ', $abertas['total'], ' sem responsável: ', $abertas['sem_responsavel'], ' calculado em: ', $abertas['calculado_em'] ?? 'ainda não', PHP_EOL;
foreach ($abertas['por_idade'] as $faixa) {
    echo $faixa['faixa'], ' ', $faixa['s1'], ' ', $faixa['s2'], PHP_EOL;
}
