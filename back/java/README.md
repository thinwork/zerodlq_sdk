# ZeroDLQ para Java

SDK de **servidor** da API v1 do ZeroDLQ. Java 11 ou superior, `java.net.http` e uma dependência direta: [Gson](https://github.com/google/gson) 2.15.0, que traz junto `error_prone_annotations` (só anotações).

> Não coloque a chave em aplicativo distribuído ao usuário: ela dá acesso aos dados do sistema.

## Instalação

O pacote ainda não está publicado no Maven Central. Instale-o a partir deste repositório, com Maven:

```sh
cd back/java
mvn install
```

No seu projeto:

```xml
<dependency>
  <groupId>br.com.thinwork</groupId>
  <artifactId>zerodlq</artifactId>
  <version>0.1.0</version>
</dependency>
```

**Verificado:** `mvn verify` e a compilação dos exemplos em Java 11 e 21 (Temurin, Linux), no CI; as oito operações contra uma instância de teste da API (Java 21, Linux, HTTP local). Não verificado: HTTPS contra um servidor real.

## Começando

```java
import br.com.thinwork.zerodlq.NovaFalha;
import br.com.thinwork.zerodlq.TipoOrigem;
import br.com.thinwork.zerodlq.ZeroDLQ;

ZeroDLQ zerodlq = new ZeroDLQ(
        System.getenv("ZERODLQ_URL"),    // https://zerodlq.exemplo.invalid
        System.getenv("ZERODLQ_CHAVE")); // zdlq_xxxxxxxx...

NovaFalha falha = new NovaFalha();
falha.tipo_origem = TipoOrigem.JOB;
falha.origem = "job-exemplo";
falha.id_origem = "execucao-000";
falha.mensagem = "linha 1";
falha.erro_mensagem = "registro não encontrado";

String guid = zerodlq.incluirFalha(falha).guid;
```

Os campos têm os mesmos nomes do contrato (`openapi.yaml`). Campo nulo não é enviado. Datas são texto ISO 8601 com fuso. Use no máximo microssegundos na fração de segundo. `Instant.now()` pode trazer nanossegundos: `Instant.now().truncatedTo(ChronoUnit.MICROS).toString()`. O cliente pode ser compartilhado entre threads: crie um e reutilize.

| Método | Faz |
|---|---|
| `incluirFalha(falha)` | Registra uma falha. |
| `alterarStatus(guid, mudanca)` | Altera somente o status. |
| `consultar(filtros)` | Uma página do período. |
| `consultarTodas(filtros)` | Percorre todas as páginas. |
| `detalhe(guid)` | Payload, headers, stack trace e histórico. |
| `agrupadas(filtros)` | Causas que mais se repetem. |
| `resumo(filtros)` | Totais, série e falhas abertas, para um painel. |
| `batimento()` | Avisa que o processo está vivo. |
| `sistemas()` | Último contato de cada sistema. |

## Paginação

```java
FiltrosConsulta filtros = new FiltrosConsulta(de, ate);
filtros.status = List.of(Status.ABERTO);

for (Falha falha : zerodlq.consultarTodas(filtros)) {
    System.out.println(falha.guid);
}
```

`de` e `ate` são obrigatórios, com janela de até 31 dias. Cada página é buscada só quando o laço chega nela.

## Resumo para o painel

```java
Resumo r = zerodlq.resumo(new FiltrosResumo(de, ate));   // sistema e tipo_origem são opcionais
System.out.println(r.intervalo + " " + r.total + " (antes: " + r.total_anterior + ")");
System.out.println(r.abertas.total + " abertas, calculado em " + r.abertas.calculado_em);
```

`de` e `ate` são obrigatórios. `FiltrosResumo` não tem `status` nem `limite`: a rota não os aceita (400). `intervalo` é `minuto`, `hora` ou `dia`, conforme a janela pedida, e `de`/`ate` da resposta trazem a janela efetiva. `abertas` ignora `de` e `ate`, e `abertas.calculado_em` é `null` até o primeiro cálculo.

Se a consulta for pesada demais, a API responde 503 com `erro` igual a `consulta_pesada` (`ZeroDLQException`, `e.erro()`): reduza o período ou filtre um sistema. O SDK não repete a chamada, e repetir a mesma não ajuda.

## Erros

```java
try {
    zerodlq.incluirFalha(falha);
} catch (ZeroDLQException e) {          // a API (ou um proxy) respondeu com erro
    System.err.println(e.status() + " " + e.erro() + " " + e.mensagem());
    e.campos().forEach(c -> System.err.println(c.campo + ": " + c.problema));
} catch (UncheckedIOException e) {      // rede ou timeout
    System.err.println(e.getCause().getMessage());
}
```

As duas exceções são não verificadas. No timeout, a causa é `HttpTimeoutException`. URL, chave ou guid inválidos geram `IllegalArgumentException` antes de qualquer requisição.

Códigos e significados em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Classes para requisições e respostas.
- Erro da API como `ZeroDLQException`.
- Paginação por cursor.
- Tempo máximo por requisição (padrão 10 s): `new ZeroDLQ(url, chave, Duration.ofSeconds(5))`.

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

Também não segue redirecionamento (3xx vira `ZeroDLQException`) e só aceita `https://`, ou `http://` para `localhost`, `127.0.0.1` e `[::1]`.

## Segurança de transporte

O SDK usa o TLS do próprio Java. Ele não escolhe versão, cifras nem grupos de troca de chaves, e não tem opção para desligar a validação do certificado.

Sobre a troca de chaves híbrida pós-quântica X25519MLKEM768:

- Segundo a [JEP 527](https://openjdk.org/jeps/527), entregue no JDK 27, as aplicações que usam `javax.net.ssl` passam a oferecê-la por padrão no TLS 1.3. Não testamos o SDK no JDK 27.
- No Temurin 21.0.13 ela **não** aparece na lista padrão de grupos (verificado).
- Não verificamos outras versões, outras distribuições nem retroportes.

Só vale se o servidor (ou o proxy à frente dele) também oferecer.

## Com JWT do seu aplicativo

O JWT do usuário do seu app é validado pelo **seu** backend, que então chama o ZeroDLQ com a chave. A API v1 não aceita o JWT no lugar da chave.

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios. Depois de `mvn package dependency:copy-dependencies`, no Linux ou macOS:

```sh
CP="target/zerodlq-0.1.0.jar:target/dependency/gson-2.15.0.jar"
javac -encoding UTF-8 -cp "$CP" -d target/exemplos exemplos/*.java
ZERODLQ_URL=https://zerodlq.exemplo.invalid ZERODLQ_CHAVE=zdlq_xxxxxxxx... java -cp "$CP:target/exemplos" IncluirFalha
```

No Windows (PowerShell):

```powershell
$CP = "target/zerodlq-0.1.0.jar;target/dependency/gson-2.15.0.jar"
javac -encoding UTF-8 -cp $CP -d target/exemplos (Get-ChildItem exemplos/*.java).FullName
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
java -cp "$CP;target/exemplos" IncluirFalha
```

## Desenvolvimento

```sh
mvn test   # testes sem rede externa (servidor falso em 127.0.0.1)
```

Sem Maven, com os jars do Gson e do `junit-platform-console-standalone` em `lib/` (no Windows, troque `:` por `;`):

```sh
javac --release 11 -encoding UTF-8 -cp lib/gson-2.15.0.jar -d target/classes $(find src/main -name '*.java')
javac --release 11 -encoding UTF-8 -cp "target/classes:lib/*" -d target/test-classes $(find src/test -name '*.java')
java -jar lib/junit-platform-console-standalone-1.14.5.jar execute -cp target/test-classes:target/classes:lib/gson-2.15.0.jar --scan-classpath
```

No Windows, se o Java falhar com `Unable to establish loopback connection`, aponte o socket interno do JDK para outra pasta: `-Djdk.net.unixdomain.tmpdir=C:/Windows/Temp` (no Maven, dentro de `-DargLine="..."`; não testado).
