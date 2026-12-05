<?php

declare(strict_types=1);

namespace ZeroDLQ;

final class Status
{
    public const ABERTO = 1;
    public const REPROCESSADO = 2;
    public const FECHADO = 3;
    public const CANCELADO = 4;
}
