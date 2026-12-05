# ZeroDLQ para PHP

SDK de **servidor** da API v1 do ZeroDLQ. PHP 8.2 ou superior, com as extensões `curl` e `json`; sem outras dependências.

> A chave dá acesso aos dados do sistema: ela fica no servidor, nunca em HTML ou JavaScript entregue ao navegador.

**O que foi testado:** somente PHP 8.3.33 (Windows, ZTS), com testes sem rede e uma conferência manual contra um servidor HTTP local. Não foi testado em outras versões, em Linux nem contra uma instalação real do ZeroDLQ.

## Instalação

O pacote ainda não está publicado no Packagist. Clone este repositório e aponte o Composer para a pasta, no `composer.json` do seu projeto:

```json
{
    "repositories": [{ "type": "path", "url": "caminho/para/o/repositorio/back/php" }],
    "require": { "zerodlq/zerodlq": "*@dev" }
}
```

O `composer.json` do SDK ainda não foi validado com o Composer. Sem Composer, faça `require` dos quatro arquivos de `src/`, como em [exemplos/_cliente.php](exemplos/_cliente.php).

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

A troca de chaves híbrida X25519MLKEM768 é oferecida por padrão a partir do [OpenSSL 3.5](https://openssl-library.org/news/openssl-3.5-notes/), e só é usada se o servidor também a oferecer. O ambiente de teste deste SDK usa OpenSSL 3.0.21, anterior a essa versão. O comportamento do PHP com OpenSSL 3.5 ou com outras bibliotecas de TLS não foi verificado.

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
