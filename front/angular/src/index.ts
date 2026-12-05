// Camada fina de Angular sobre `zerodlq-web`. Sem decoradores: o `tsc` basta para compilar.
import {
  ErrorHandler,
  Injector,
  inject,
  makeEnvironmentProviders,
  type EnvironmentProviders,
} from "@angular/core";
import { ZeroDLQNavegador, type Cabecalhos, type FalhaDoNavegador, type Opcoes } from "zerodlq-web";

export { ZeroDLQNavegador };
export type { Cabecalhos, FalhaDoNavegador, Opcoes };

/**
 * Registra o `ZeroDLQNavegador` para injeção. Passe uma função para usar `inject()` na
 * configuração, por exemplo para ler o JWT do seu serviço de autenticação.
 */
export function provideZeroDLQ(opcoes: Opcoes | (() => Opcoes)): EnvironmentProviders {
  return makeEnvironmentProviders([
    {
      provide: ZeroDLQNavegador,
      useFactory: () => new ZeroDLQNavegador(typeof opcoes === "function" ? opcoes() : opcoes),
    },
  ]);
}

/**
 * Substitui o `ErrorHandler`: mantém o `console.error` padrão e envia só o que `mapear`
 * devolver (`null` não envia nada). Exige `provideZeroDLQ`.
 */
export function provideZeroDLQErrorHandler(
  mapear: (erro: unknown) => FalhaDoNavegador | null,
): EnvironmentProviders {
  return makeEnvironmentProviders([
    {
      provide: ErrorHandler,
      useFactory: (): ErrorHandler => {
        const injetor = inject(Injector);
        const padrao = new ErrorHandler();
        return {
          handleError(erro: unknown): void {
            padrao.handleError(erro);
            try {
              const falha = mapear(erro);
              // Obtido só agora: a configuração pode depender de serviços que usam o ErrorHandler.
              if (falha) void injetor.get(ZeroDLQNavegador).enviar(falha);
            } catch (motivo) {
              // O tratador de erro não pode gerar outro erro.
              console.warn("ZeroDLQ: falha não registrada:", motivo);
            }
          },
        };
      },
    },
  ]);
}
