<?php

// Capturar a falha de um job sem perder o erro original se o registro também falhar.
declare(strict_types=1);

$zerodlq = require __DIR__ . '/_cliente.php';

function processarLinha(string $linha): void
{
    throw new RuntimeException("registro não encontrado na linha $linha");
}

$linha = '1';
try {
    processarLinha($linha);
} catch (Throwable $original) {
    try {
        $zerodlq->incluirFalha([
            'tipo_origem' => 'job',
            'origem' => 'job-exemplo',
            'id_origem' => 'execucao-000',
            'mensagem' => "linha $linha",
            'erro_classe' => $original::class,
            'erro_mensagem' => $original->getMessage(),
            // Pode trazer valores de argumentos (zend.exception_ignore_args) e não é mascarado.
            'stack_trace' => $original->getTraceAsString(),
        ]);
    } catch (Throwable $falhaNoRegistro) {
        // Guarde a falha onde você já guarda hoje (log, fila de DLQ). Não repita a
        // inclusão às cegas: se a primeira chegou, nasce um registro duplicado.
        error_log('não foi possível registrar no ZeroDLQ: ' . $falhaNoRegistro->getMessage());
    }
    throw $original; // o job continua falhando, com o erro original
}
