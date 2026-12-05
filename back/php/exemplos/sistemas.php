<?php

// Último contato de cada sistema que a chave enxerga.
declare(strict_types=1);

$zerodlq = require __DIR__ . '/_cliente.php';

foreach ($zerodlq->sistemas() as $s) {
    echo $s['sistema'], ' ', $s['ultimo_contato_em'], PHP_EOL;
}
