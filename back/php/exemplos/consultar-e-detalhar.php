<?php

// Percorrer as falhas abertas dos últimos 7 dias e ver o detalhe da primeira.
declare(strict_types=1);

use ZeroDLQ\Status;

$zerodlq = require __DIR__ . '/_cliente.php';

$primeiro = null;
foreach ($zerodlq->consultarTodas(periodo(7) + ['status' => [Status::ABERTO]]) as $falha) {
    $primeiro ??= $falha['guid'];
    echo $falha['guid'], ' ', $falha['origem'], ' ', $falha['erro_mensagem'], PHP_EOL;
}

if ($primeiro !== null) {
    print_r($zerodlq->detalhe($primeiro)['historico']);
}
