<?php

declare(strict_types=1);

namespace ZeroDLQ;

/**
 * A requisição não teve resposta (rede, TLS, timeout). getCode() é o código do cURL.
 * A inclusão pode ou não ter chegado: reenviar às cegas pode duplicar.
 */
final class TransporteException extends \RuntimeException
{
}
