<?php

// Avisar a cada 5 minutos que o processo está vivo. Em um worker de longa duração,
// chame batimento() de dentro do laço que consome as mensagens.
declare(strict_types=1);

$zerodlq = require __DIR__ . '/_cliente.php';

while (true) {
    try {
        $zerodlq->batimento();
    } catch (RuntimeException $e) {
        error_log('batimento falhou: ' . $e->getMessage());
    }
    sleep(5 * 60);
}
