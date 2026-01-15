# LocalStack - SQS & SNS (Ambiente de Desenvolvimento)

**Leia em:** [English](README.md) · [Português (BR)](README.pt-BR.md)

---

Este guia explica como subir o **LocalStack** via Docker Compose, configurar filas **SQS**, tópicos **SNS** e como integrar no backend durante o desenvolvimento.

O objetivo é fornecer um ambiente local simples, reprodutível e idempotente para que qualquer dev possa criar/consumir filas e tópicos sem depender da AWS.

---

## 📦 Requisitos

- [Docker](https://docs.docker.com/get-docker/) e [Docker Compose](https://docs.docker.com/compose/) instalados  
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) (opcional)  
- [LocalStack CLI](https://docs.localstack.cloud/getting-started/installation/#localstack-cli) (opcional)  
- `make` (opcional, para usar os atalhos do `Makefile`)

---

## ⚙️ Setup

1. **Copie o arquivo `.env` de exemplo**:

   ```bash
   cp .env-example .env
   ```

2. **Suba o LocalStack**:

   ```bash
   make up-localstack
   ```

   ou manualmente:

   ```bash
   docker compose -f docker-compose-dev.yml --profile sqs up -d
   ```

3. **Verifique os serviços**:

   ```bash
   make ps-localstack
   ```

   ou:

   ```bash
   docker compose -f docker-compose-dev.yml ps
   ```

---

## 🪣 Criando Filas SQS

### Criar uma fila simples
```bash
docker exec -it localstack awslocal sqs create-queue --queue-name test-queue
```

### Criar fila FIFO
```bash
docker exec -it localstack awslocal sqs create-queue --queue-name orders-queue.fifo --attributes FifoQueue=true,ContentBasedDeduplication=true
```

### Listar filas
```bash
docker exec -it localstack awslocal sqs list-queues
```

### Enviar mensagem
```bash
docker exec -it localstack awslocal sqs send-message --queue-url http://localhost:4566/000000000000/test-queue --message-body '{"orderId": 123, "status": "pending"}'
```

### Consumir mensagens
```bash
docker exec -it localstack awslocal sqs receive-message --queue-url http://localhost:4566/000000000000/test-queue
```

---

## 📢 Criando Tópicos SNS

### Criar tópico
```bash
docker exec -it localstack awslocal sns create-topic --name events-topic
```

### Listar tópicos
```bash
docker exec -it localstack awslocal sns list-topics
```

### Assinar uma fila ao tópico
```bash
docker exec -it localstack awslocal sns subscribe --topic-arn arn:aws:sns:us-east-1:000000000000:events-topic --protocol sqs --notification-endpoint arn:aws:sqs:us-east-1:000000000000:test-queue
```

### Publicar mensagem no tópico
```bash
docker exec -it localstack awslocal sns publish --topic-arn arn:aws:sns:us-east-1:000000000000:events-topic --message '{"event": "user.created", "id": 42}'
```

---

## 🔄 Bootstrap automático

No diretório [`localstack/init`](./localstack/init) existem scripts e arquivos JSON (`queues.json`, `topics.json`, `subscriptions.json`) que são lidos pelo LocalStack **sempre que o container sobe**.

Isso garante que filas/tópicos sejam criados de forma idempotente para todos os devs.

### Exemplo `queues.json`
```json
{
  "queues": [
    {
      "name": "test-queue",
      "attributes": {
        "VisibilityTimeout": "30",
        "MessageRetentionPeriod": "1209600"
      }
    },
    {
      "name": "test-queue-dlq",
      "attributes": {
        "MessageRetentionPeriod": "1209600"
      }
    },
    {
      "name": "orders-queue.fifo",
      "attributes": {
        "FifoQueue": "true",
        "ContentBasedDeduplication": "true"
      }
    }
  ]
}
```

### Exemplo `topics.json`
```json
{
  "topics": [
    {
      "name": "events-topic"
    }
  ]
}
```

### Exemplo `subscriptions.json`
```json
{
  "subscriptions": [
    {
      "topic": "events-topic",
      "protocol": "sqs",
      "endpoint": "arn:aws:sqs:us-east-1:000000000000:test-queue"
    }
  ]
}
```

Basta editar os arquivos e reiniciar o LocalStack:

```bash
make down-localstack && make up-localstack
```

---

## 🖥️ Integração com o Backend

Configure o backend para usar as credenciais fake do LocalStack:

```env
# LocalStack
AWS_DEFAULT_REGION=us-east-1
AWS_ACCESS_KEY_ID=test
AWS_SECRET_ACCESS_KEY=test
AWS_ENDPOINT=http://host.docker.internal:4566/

# Filas SQS - LocalStack
TEST_QUEUE_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/test-queue
TEST_QUEUE_DLQ_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/test-queue-dlq
ORDERS_QUEUE_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/orders-queue.fifo

# Tópico SNS - LocalStack
EVENTS_TOPIC_ARN=arn:aws:sns:us-east-1:000000000000:events-topic
```

**Nota:** Use `http://host.docker.internal:4566/` no `AWS_ENDPOINT` se o código rodar dentro de um container Docker. Use `http://localhost:4566` se rodar diretamente na máquina.

### Exemplo Node.js - SQS (AWS SDK v3)
```ts
import { SQSClient, SendMessageCommand } from "@aws-sdk/client-sqs";

const sqs = new SQSClient({
  region: process.env.AWS_DEFAULT_REGION,
  endpoint: process.env.AWS_ENDPOINT,
  credentials: {
    accessKeyId: process.env.AWS_ACCESS_KEY_ID!,
    secretAccessKey: process.env.AWS_SECRET_ACCESS_KEY!
  }
});

await sqs.send(new SendMessageCommand({
  QueueUrl: process.env.TEST_QUEUE_URL!,
  MessageBody: JSON.stringify({ hello: "world" })
}));
```

### Exemplo Node.js - SNS (AWS SDK v3)
```ts
import { SNSClient, PublishCommand } from "@aws-sdk/client-sns";

const sns = new SNSClient({
  region: process.env.AWS_DEFAULT_REGION,
  endpoint: process.env.AWS_ENDPOINT,
  credentials: {
    accessKeyId: process.env.AWS_ACCESS_KEY_ID!,
    secretAccessKey: process.env.AWS_SECRET_ACCESS_KEY!
  }
});

await sns.send(new PublishCommand({
  TopicArn: process.env.EVENTS_TOPIC_ARN!,
  Message: JSON.stringify({ event: "user.created", id: 42 })
}));
```

---

## 🛠️ Atalhos (`Makefile`)

### Localstack - Gerenciamento
- `make up-localstack` → Subir o LocalStack
- `make down-localstack` → Parar o LocalStack
- `make logs-localstack` → Ver logs em tempo real
- `make ps-localstack` → Ver status dos containers
- `make purge-localstack && make up-localstack` → Resetar tudo (limpa dados)

### Localstack - Consulta
- `make queues-localstack` → Listar todas as filas
- `make topics-localstack` → Listar todos os tópicos

---

## 📝 Notas Importantes

- ⚠️ **Produção**: Comente as URLs do LocalStack no `.env` quando for usar SQS real da AWS
- 💾 **Persistência**: Os dados são salvos em `localstack/volume/` (gitignored)
- 🔄 **Bootstrap**: Recursos são criados automaticamente a cada inicialização
- 🐳 **Docker**: Requer acesso ao socket do Docker (`/var/run/docker.sock`)

---

## 📚 Referências

- 📘 [LocalStack Docs](https://docs.localstack.cloud/)  
- 📘 [AWS CLI - SQS](https://docs.aws.amazon.com/cli/latest/reference/sqs/index.html)  
- 📘 [AWS CLI - SNS](https://docs.aws.amazon.com/cli/latest/reference/sns/index.html)  
- 📘 [AWS SDK v3 (Node.js)](https://docs.aws.amazon.com/AWSJavaScriptSDK/v3/latest/)  
- 📘 [Exemplos LocalStack + AWS SDK](https://docs.localstack.cloud/user-guide/integrations/sdks/)  

---

## ✅ Resumo

- Suba o LocalStack com `make up-localstack`  
- Configure filas/tópicos via JSON ou `awslocal`  
- Consuma no backend com `AWS_ENDPOINT=http://localhost:4566`  
- Todos os devs têm ambiente padronizado, mas flexível para criar suas próprias filas.
