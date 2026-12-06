# ZeroDLQ para Python

SDK de **servidor** da API v1 do ZeroDLQ. Só biblioteca padrão; Python 3.11 ou superior. Integração opcional com Django.

> A chave dá acesso aos dados do sistema: use só no servidor, lida de variável de ambiente ou cofre.

## Instalação

O pacote ainda não está publicado no PyPI. Instale a partir deste repositório:

```sh
pip install ./back/python            # só o cliente
pip install "./back/python[django]"  # cliente + Django 5.2 ou superior
```

## Começando

```python
import os
from zerodlq import ZeroDLQ

zerodlq = ZeroDLQ(
    url=os.environ["ZERODLQ_URL"],      # https://zerodlq.exemplo.invalid
    chave=os.environ["ZERODLQ_CHAVE"],  # zdlq_xxxxxxxx...
)

guid = zerodlq.incluir_falha({
    "tipo_origem": "job",
    "origem": "job-exemplo",
    "id_origem": "execucao-000",
    "mensagem": "linha 1",
    "erro_mensagem": "registro não encontrado",
})["guid"]
```

Entradas e respostas são `dict` com os nomes de campo do contrato (`openapi.yaml`), descritos por `TypedDict`. Datas são texto ISO 8601 com fuso.

| Método | Faz |
|---|---|
| `incluir_falha(falha)` | Registra uma falha. |
| `alterar_status(guid, mudanca)` | Altera somente o status. |
| `consultar(filtros)` | Uma página do período. |
| `consultar_todas(filtros)` | Percorre todas as páginas. |
| `detalhe(guid)` | Payload, headers, stack trace e histórico. |
| `agrupadas(filtros)` | Causas que mais se repetem. |
| `resumo(filtros)` | Totais, série e falhas abertas, para um painel. |
| `batimento()` | Avisa que o processo está vivo. |
| `sistemas()` | Último contato de cada sistema. |

## Paginação

```python
from zerodlq import Status

for falha in zerodlq.consultar_todas({"de": de, "ate": ate, "status": [Status.ABERTO]}):
    print(falha["guid"])
```

`de` e `ate` são obrigatórios, com janela de até 31 dias.

## Resumo

```python
resumo = zerodlq.resumo({"de": de, "ate": ate, "sistema": "sistema-exemplo"})
print(resumo["total"], resumo["total_anterior"], resumo["abertas"]["total"])
```

`de` e `ate` são obrigatórios; `sistema` e `tipo_origem` são opcionais. A rota não aceita `status` nem `limite`, e o SDK não os envia. A resposta traz `intervalo` (`minuto`, `hora` ou `dia`), `serie`, `total`, `total_anterior`, `por_sistema`, `por_classe`, `por_tipo` e `abertas`; `abertas["calculado_em"]` é `None` até o primeiro cálculo. Com janela acima de 1 h, `de` e `ate` da resposta são a janela efetiva, em horas cheias UTC.

Se a consulta passar do tempo permitido, a API responde 503 `consulta_pesada`, que sai como `ZeroDLQError` com `erro == "consulta_pesada"`. Repetir a mesma chamada não ajuda: reduza o período ou filtre um sistema. O SDK não repete.

## Erros

```python
from zerodlq import ZeroDLQError

try:
    zerodlq.incluir_falha(falha)
except ZeroDLQError as erro:
    print(erro.status, erro.erro, erro.mensagem, erro.campos)
except OSError as erro:
    print("rede ou timeout:", erro)  # urllib.error.URLError, TimeoutError, ConnectionError
```

Uma conexão interrompida no meio da resposta também pode sair como `http.client.HTTPException`.

Códigos e significados em [docs/erros.md](../../docs/erros.md).

## O que o SDK acrescenta à chamada HTTP

- Autenticação e `Content-Type`.
- Tipos para requisições e respostas.
- Erro da API como `ZeroDLQError`.
- Paginação por cursor.
- `timeout` (padrão 10 s), aplicado à conexão e a cada leitura ou escrita no socket; não é um limite para a chamada inteira.

Ele **não repete requisições**. A inclusão aceita duplicata: se você reenviar depois de um timeout, podem nascer dois registros.

## Django

```python
# settings.py
ZERODLQ = {
    "URL": os.environ["ZERODLQ_URL"],
    "API_KEY": os.environ["ZERODLQ_CHAVE"],
    "TIMEOUT": 2,  # segundos; padrão 10
    # "ANTES_DE_ENVIAR": "meuapp.zerodlq.mascarar",
}

MIDDLEWARE = [
    # ...
    "zerodlq.django.ZeroDLQMiddleware",  # por último
]
```

Use o nome `API_KEY`: com ele o Django oculta o valor nos relatórios de erro. Configuração ausente ou URL inválida impede a aplicação de subir.

O middleware registra a exceção não tratada de uma view como `tipo_origem` `"api"`:

| Campo | Conteúdo |
|---|---|
| `origem` | Método e rota do urlconf (`GET /pedidos/<int:id>/`), não o caminho preenchido. |
| `id_origem` | UUID gerado pelo SDK. |
| `mensagem` | Texto fixo com método e rota. |
| `erro_classe`, `erro_mensagem`, `stack_trace` | Da exceção, cortados nos limites do contrato. |
| `ocorrido_em` | Hora do registro, em UTC. |

Por padrão ele **não envia** corpo, cabeçalhos, query string nem usuário.

> **Atenção a dado pessoal:** a mensagem da exceção e o stack trace vão como estão e a API não os mascara. Uma mensagem de erro pode citar valores da requisição ou do banco. Mascare em `ANTES_DE_ENVIAR`.

`ANTES_DE_ENVIAR` recebe `(falha, request)` e devolve a falha, alterada ou não, ou `None` para não registrar. Se a função lançar erro, nada é enviado.

```python
def mascarar(falha, request):
    falha["erro_mensagem"] = "(omitida)"
    falha.pop("stack_trace", None)
    return falha
```

> **Latência:** o envio acontece **dentro da requisição**, antes da resposta de erro. Se o ZeroDLQ estiver lento ou fora do ar, cada requisição com exceção espera até o `TIMEOUT` e ocupa o worker nesse tempo. Use um `TIMEOUT` curto; se isso não bastar, registre as falhas pela sua fila de tarefas em vez de usar o middleware.

Se o registro falhar, a resposta não muda: o erro é anotado no logger `zerodlq` (aviso) e a falha **não é reenviada**.

Não são registrados: `Http404`, `PermissionDenied`, `SuspiciousOperation`, `BadRequest` e erro de multipart (o Django os transforma em 4xx); exceções lançadas dentro de outros middlewares; e as que outro middleware já converteu em resposta.

Fora do middleware (tarefas, comandos), use o mesmo cliente configurado:

```python
from zerodlq.django import cliente

cliente().batimento()
```

## Segurança de transporte

- Só `https://`; `http://` apenas para `localhost`, `127.0.0.1` e `[::1]` (sem proxy nesses casos).
- Redirecionamento não é seguido: vira `ZeroDLQError`, e a chave não é reenviada.
- Em `https`, o proxy das variáveis de ambiente do sistema é respeitado, como no `urllib`.
- O SDK usa o TLS do runtime (módulo `ssl`) com validação de certificado; não fixa curvas, cifras nem versão e não há opção para desligar a validação.
- Troca de chaves híbrida (X25519MLKEM768): depende do OpenSSL ligado ao seu Python e de o servidor também oferecê-la. Veja o seu com `python -c "import ssl; print(ssl.OPENSSL_VERSION)"`.
- Verificado em 05/12/2026 pelo ClientHello enviado pelo SDK, no Windows: Python 3.14.10 com OpenSSL 3.5.9 oferece X25519MLKEM768; Python 3.11.9 com OpenSSL 3.0.13 não oferece. A versão do Python sozinha não decide: outra distribuição pode trazer outro OpenSSL. O OpenSSL passou a oferecer por padrão na [3.5](https://openssl-library.org/news/openssl-3.5-notes/).

## Exemplos

Em [exemplos/](exemplos/), com dados fictícios. Com o pacote instalado:

```sh
ZERODLQ_URL=https://zerodlq.exemplo.invalid ZERODLQ_CHAVE=zdlq_xxxxxxxx... python exemplos/incluir_falha.py
```

No PowerShell:

```powershell
$env:ZERODLQ_URL = "https://zerodlq.exemplo.invalid"
$env:ZERODLQ_CHAVE = "zdlq_xxxxxxxx..."
python exemplos/incluir_falha.py
```

## Desenvolvimento

Dentro de `back/python`, com um ambiente virtual ativo:

```sh
pip install -e ".[django]"
python -m unittest discover -s tests
```

Os testes usam um servidor falso em `127.0.0.1`, sem rede externa. Sem Django instalado, os testes dele são pulados.

Testado no CI em Linux com Python 3.11 (Django 5.2) e 3.12, 3.13 e 3.14 (Django 6.1), e antes em Windows com 3.11 e 3.14, com o middleware em WSGI e ASGI pelos clientes de teste do Django. O cliente passou pelas oito operações contra uma instância de teste da API (Python 3.13, Linux, HTTP local). Não testado: macOS, um servidor de aplicação real, DRF, proxy HTTP, o middleware contra a API e HTTPS contra um servidor real.
