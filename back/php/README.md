# ZeroDLQ para PHP

SDK de **servidor** da API v1 do ZeroDLQ. PHP 8.2 ou superior, com as extensões `curl` e `json`; sem outras dependências.

> A chave dá acesso aos dados do sistema: ela fica no servidor, nunca em HTML ou JavaScript entregue ao navegador.

**O que foi testado:** os testes sem rede em PHP 8.2, 8.3, 8.4 e 8.5 no Linux e em PHP 8.3 no Windows; no Linux, também uma conexão HTTPS contra um servidor de teste local, com certificado não confiável e nome que não confere recusados. O CI repete os testes em PHP 8.2 a 8.5 (Linux), com `composer validate` e a instalação por `path`. As oito operações passaram contra uma instância de teste da API (PHP 8.4, Linux, HTTP local); HTTPS contra uma instalação real do ZeroDLQ não foi testado.

## Instalação

O pacote ainda não está publicado no Packagist. Clone este repositório e aponte o Composer para a pasta, no `composer.json` do seu projeto:

```json
{
    "repositories": [{ "type": "path", "url": "caminho/para/o/repositorio/back/php" }],
    "require": { "zerodlq/zerodlq": "*@dev" }
}
```

O `composer.json` passa em `composer validate --strict`, e a instalação por `path` foi testada com o Composer 2.11.3. Sem Composer, faça `require` dos quatro arquivos de `src/`, como em [exemplos/_cliente.php](exemplos/_cliente.php).

## Começando

```php
use ZeroDLQ\ZeroDLQ;

require 'vendor/autoload.php';

$zerodlq = new ZeroDLQ(
    getenv('ZERODLQ_URL'),   // https://zerodlq.exemplo.invalid
    getenv('ZERODLQ_CHAVE'), // zdlq_xxxxxxxx...
);

$falha = $zerodlq->incluirFalha([
    'tipo_origem' => 'job',
    'origem' => 'job-exemplo',
    'id_origem' => 'execucao-000',
    'mensagem' => 'linha 1',
    'erro_mensagem' => 'registro não encontrado',
]);

echo $falha['guid'];
```

Entradas e respostas são arrays associativos com os nomes do contrato (`openapi.yaml`). Os textos precisam ser UTF-8 válido; para payload binário, envie `base64_encode(...)` com `'mensagem_base64' => true`.

| Método | Faz |
|---|---|
| `incluirFalha($falha)` | Registra uma falha. |
| `alterarStatus($guid, $mudanca)` | Altera somente o status. |
| `consultar($filtros)` | Uma página do período. |
| `consultarTodas($filtros)` | Percorre todas as páginas. |
| `detalhe($guid)` | Payload, headers, stack trace e histórico. |
| `agrupadas($filtros)` | Causas que mais se repetem. |
| `resumo($filtros)` | Totais, série e falhas abertas, para um painel. |
| `batimento()` | Avisa que o processo está vivo. |
| `sistemas()` | Último contato de cada sistema. |

Os valores de status estão em `ZeroDLQ\Status`.

## Paginação

```php
foreach ($zerodlq->consultarTodas(['de' => $de, 'ate' => $ate, 'status' => [1]]) as $falha) {
    echo $falha['guid'], PHP_EOL;
}
```

`de` e `ate` são obrigatórios, em ISO 8601 com fuso (`DATE_ATOM`), com janela de até 31 dias.

## Resumo

```php
$resumo = $zerodlq->resumo(['de' => $de, 'ate' => $ate, 'sistema' => 'sistema-exemplo']);
echo $resumo['total'], ' ', $resumo['total_anterior'], ' ', $resumo['abertas']['total'], PHP_EOL;
```

`de` e `ate` são obrigatórios; `sistema` e `tipo_origem` são opcionais. A rota não aceita `status` nem `limite`, e o SDK não os envia. A resposta traz `intervalo` (`minuto`, `hora` ou `dia`), `serie`, `total`, `total_anterior`, `por_sistema`, `por_classe`, `por_tipo` e `abertas`; `abertas['calculado_em']` é `null` até o primeiro cálculo. Com janela acima de 1 h, `de` e `ate` da resposta são a janela efetiva, em horas cheias UTC.

Se a consulta passar do tempo permitido, a API responde 503 `consulta_pesada`, que sai como `ZeroDLQException` com `erro === 'consulta_pesada'`. Repetir a mesma chamada não ajuda: reduza o período ou filtre um sistema. O SDK não repete.

## Erros

```php
use ZeroDLQ\TransporteException;
use ZeroDLQ\ZeroDLQException;

try {
    $zerodlq->incluirFalha($falha);
} catch (ZeroDLQException $e) {
    // A API respondeu com erro (ou veio uma resposta inesperada, inclusive 3xx).
    error_log("$e->status $e->erro {$e->getMessage()} " . json_encode($e->campos));
} catch (TransporteException $e) {
    // Rede, TLS ou timeout. getCode() é o código do cURL.
    error_log($e->getMessage());
}
```

Argumento inválido (URL, chave, guid) lança `InvalidArgumentException`; texto que não é UTF-8 lança `JsonException` antes do envio.

Códigos e significados em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Erro da API como `ZeroDLQException`.
- Paginação por cursor.
- Tempo máximo por requisição: terceiro argumento do construtor, `timeoutMs`, padrão 10000.

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

Proxy: o cURL usa as variáveis de ambiente habituais (`HTTPS_PROXY`). Em `http://` local o SDK ignora proxy.

## Segurança de transporte

- Só `https://`; `http://` apenas para `localhost`, `127.0.0.1` e `[::1]`.
- Redirecionamento não é seguido, para a chave não ir a outro endereço.
- A validação do certificado fica ligada e não há opção para desligá-la. O quarto argumento do construtor (`transporte`) substitui o cURL inteiro e existe para testes: quem o usar passa a responder por essas garantias.
- Se o PHP no Windows acusar `unable to get local issuer certificate`, configure o arquivo de autoridades certificadoras em `curl.cainfo` no `php.ini`. Não desligue a validação.

O SDK usa o TLS da biblioteca com que o cURL do seu PHP foi compilado e não fixa versão, cifras nem curvas. Veja qual é:

```sh
php -r "echo curl_version()['ssl_version'], PHP_EOL;"
```

A troca de chaves híbrida X25519MLKEM768 é oferecida por padrão a partir do [OpenSSL 3.5](https://openssl-library.org/news/openssl-3.5-notes/), e só é usada se o servidor também a oferecer. Verificado no Linux com PHP 8.2 a 8.5, libcurl 8.14.1 e OpenSSL 3.5.9: o SDK conectou a um servidor de teste que só aceitava X25519MLKEM768. O PHP 8.3 para Windows usado nos testes vem com OpenSSL 3.0.21, anterior à 3.5. Outras bibliotecas de TLS não foram verificadas.

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios:

```sh
ZERODLQ_URL=https://zerodlq.exemplo.invalid ZERODLQ_CHAVE=zdlq_xxxxxxxx... php exemplos/incluir-falha.php
```

No PowerShell:

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
php exemplos/incluir-falha.php
```

## Desenvolvimento

```sh
php test/client_test.php   # testes, sem rede
```

## Licença

Apache-2.0. Veja [LICENSE](LICENSE) e [NOTICE](NOTICE).
