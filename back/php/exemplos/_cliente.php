<?php

// Cliente usado pelos exemplos. Defina antes de rodar:
//   ZERODLQ_URL=https://zerodlq.exemplo.invalid
//   ZERODLQ_CHAVE=zdlq_xxxxxxxx...
// Com Composer, troque os require abaixo por: require 'vendor/autoload.php';
declare(strict_types=1);

foreach (['Status', 'TransporteException', 'ZeroDLQException', 'ZeroDLQ'] as $classe) {
    require_once __DIR__ . "/../src/$classe.php";
}

/** Últimos $dias no formato aceito pela consulta. */
function periodo(int $dias): array
{
    $ate = new DateTimeImmutable('now', new DateTimeZone('UTC'));
    return ['de' => $ate->modify("-$dias days")->format(DATE_ATOM), 'ate' => $ate->format(DATE_ATOM)];
}

return new ZeroDLQ\ZeroDLQ((string) getenv('ZERODLQ_URL'), (string) getenv('ZERODLQ_CHAVE'));
