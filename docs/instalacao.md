# Instalação

## Requisitos

- Uma instalação do ZeroDLQ acessível por HTTPS.
- Uma chave de API do sistema que vai registrar as falhas.

## TypeScript / Node.js

Node.js 18 ou superior. O pacote ainda não está publicado no npm; gere-o a partir do repositório:

```sh
cd back/typescript
npm install
npm run build
npm pack
```

No seu projeto:

```sh
npm install caminho/para/zerodlq-0.1.0.tgz
```

## Configuração

Guarde o endereço e a chave fora do código, em variáveis de ambiente ou cofre de segredos:

```sh
ZERODLQ_URL=https://zerodlq.exemplo.invalid
ZERODLQ_CHAVE=zdlq_xxxxxxxx...
```
