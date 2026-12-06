<?php

declare(strict_types=1);

namespace ZeroDLQ;

/** Resposta de erro da API. A mensagem está em getMessage(). */
final class ZeroDLQException extends \RuntimeException
{
    /**
     * @param int $status Status HTTP.
     * @param string $erro Código do erro: validacao, nao_autenticado, nao_encontrada,
     *                     transicao_invalida, muito_grande, tipo_nao_suportado, indisponivel, consulta_pesada,
     *                     interno.
     * @param list<array{campo: string, problema: string}> $campos
     */
    public function __construct(
        public readonly int $status,
        public readonly string $erro,
        string $mensagem,
        public readonly array $campos = [],
    ) {
        parent::__construct($mensagem);
    }
}
