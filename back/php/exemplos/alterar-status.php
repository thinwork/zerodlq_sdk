<?php

// Depois de reenviar a operação no seu sistema, avise o ZeroDLQ.
// Uso: php alterar-status.php <guid>
declare(strict_types=1);

use ZeroDLQ\Status;
use ZeroDLQ\ZeroDLQException;

$zerodlq = require __DIR__ . '/_cliente.php';

try {
    $r = $zerodlq->alterarStatus($argv[1] ?? '', [
        'status' => Status::REPROCESSADO,
        'motivo' => 'reenviado após correção do cadastro',
        'usuario' => 'usuario.exemplo',
    ]);
    echo $r['status_anterior'], ' -> ', $r['status'], PHP_EOL;
} catch (ZeroDLQException $e) {
    if ($e->erro !== 'transicao_invalida') {
        throw $e;
    }
    echo 'a falha já está em um status que não permite essa mudança', PHP_EOL;
}
