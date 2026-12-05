<?php

// Causas que mais se repetem nos últimos 30 dias.
declare(strict_types=1);

$zerodlq = require __DIR__ . '/_cliente.php';

foreach ($zerodlq->agrupadas(periodo(30) + ['limite' => 10]) as $grupo) {
    echo $grupo['total'], ' ', $grupo['origem'], ' ', $grupo['exemplo_erro_mensagem'], ' ', json_encode($grupo['por_status']), PHP_EOL;
}
