<?php

// Registrar uma falha de um consumidor de fila.
declare(strict_types=1);

$zerodlq = require __DIR__ . '/_cliente.php';

$falha = $zerodlq->incluirFalha([
    'tipo_origem' => 'kafka',
    'origem' => 'exemplo.pedidos',
    'grupo' => 'grupo-exemplo',
    'particao' => 0,
    'offset_origem' => 1,
    'chave' => 'PEDIDO-000',
    'mensagem' => json_encode([
        'pedido' => 'PEDIDO-000',
        'cliente' => ['cpf' => '000.000.000-00', 'email' => 'cliente@exemplo.invalid'],
    ], JSON_THROW_ON_ERROR),
    'erro_classe' => 'ErroDeValidacao',
    'erro_mensagem' => 'campo valor ausente',
    'tentativas' => 3,
    'ocorrido_em' => (new DateTimeImmutable())->format(DATE_ATOM),
]);

echo $falha['guid'], ' ', $falha['status'], PHP_EOL;
