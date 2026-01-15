# LocalStack - SQS & SNS (Dev Environment)

**Read this in:** [English](README.md) · [Português (BR)](README.pt-BR.md)

---

This guide explains how to set up **LocalStack** via Docker Compose, configure **SQS** queues, **SNS** topics, and how to integrate them into your backend during development.

The goal is to provide a simple, reproducible, and idempotent local environment so any developer can create/consume queues and topics without depending on AWS.

---

## 📦 Requirements

- [Docker](https://docs.docker.com/get-docker/) and [Docker Compose](https://docs.docker.com/compose/) installed  
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) (optional)  
- [LocalStack CLI](https://docs.localstack.cloud/getting-started/installation/#localstack-cli) (optional)  
- `make` (optional, to use `Makefile` shortcuts)

---

## ⚙️ Setup

1. **Copy the example `.env` file**:

   ```bash
   cp .env-example .env
   ```

2. **Start LocalStack**:

   ```bash
   make up-localstack
   ```

   or manually:

   ```bash
   docker compose -f docker-compose-dev.yml --profile sqs up -d
   ```

3. **Verify services**:

   ```bash
   make ps-localstack
   ```

   or:

   ```bash
   docker compose -f docker-compose-dev.yml ps
   ```

---

## 🪣 Creating SQS Queues

### Create a simple queue
```bash
docker exec -it localstack awslocal sqs create-queue --queue-name test-queue
```

### Create FIFO queue
```bash
docker exec -it localstack awslocal sqs create-queue --queue-name orders-queue.fifo --attributes FifoQueue=true,ContentBasedDeduplication=true
```

### List queues
```bash
docker exec -it localstack awslocal sqs list-queues
```

### Send message
```bash
docker exec -it localstack awslocal sqs send-message --queue-url http://localhost:4566/000000000000/test-queue --message-body '{"orderId": 123, "status": "pending"}'
```

### Consume messages
```bash
docker exec -it localstack awslocal sqs receive-message --queue-url http://localhost:4566/000000000000/test-queue
```

---

## 📢 Creating SNS Topics

### Create topic
```bash
docker exec -it localstack awslocal sns create-topic --name events-topic
```

### List topics
```bash
docker exec -it localstack awslocal sns list-topics
```

### Subscribe a queue to a topic
```bash
docker exec -it localstack awslocal sns subscribe --topic-arn arn:aws:sns:us-east-1:000000000000:events-topic --protocol sqs --notification-endpoint arn:aws:sqs:us-east-1:000000000000:test-queue
```

### Publish message to topic
```bash
docker exec -it localstack awslocal sns publish --topic-arn arn:aws:sns:us-east-1:000000000000:events-topic --message '{"event": "user.created", "id": 42}'
```

---

## 🔄 Automatic Bootstrap

In the [`localstack/init`](./localstack/init) directory, there are scripts and JSON files (`queues.json`, `topics.json`, `subscriptions.json`) that are read by LocalStack **every time the container starts**.

This ensures that queues/topics are created idempotently for all developers.

### Example `queues.json`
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

### Example `topics.json`
```json
{
  "topics": [
    {
      "name": "events-topic"
    }
  ]
}
```

### Example `subscriptions.json`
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

Just edit the files and restart LocalStack:

```bash
make down-localstack && make up-localstack
```

---

## 🖥️ Backend Integration

Configure your backend to use LocalStack's fake credentials:

```env
# LocalStack
AWS_DEFAULT_REGION=us-east-1
AWS_ACCESS_KEY_ID=test
AWS_SECRET_ACCESS_KEY=test
AWS_ENDPOINT=http://host.docker.internal:4566/

# SQS Queues - LocalStack
TEST_QUEUE_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/test-queue
TEST_QUEUE_DLQ_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/test-queue-dlq
ORDERS_QUEUE_URL=http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/orders-queue.fifo

# SNS Topic - LocalStack
EVENTS_TOPIC_ARN=arn:aws:sns:us-east-1:000000000000:events-topic
```

**Note:** Use `http://host.docker.internal:4566/` in `AWS_ENDPOINT` if your code runs inside a Docker container. Use `http://localhost:4566` if running directly on your machine.

### Node.js Example - SQS (AWS SDK v3)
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

### Node.js Example - SNS (AWS SDK v3)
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

## 🛠️ Shortcuts (`Makefile`)

### Localstack - Management
- `make up-localstack` → Start LocalStack
- `make down-localstack` → Stop LocalStack
- `make logs-localstack` → View real-time logs
- `make ps-localstack` → View container status
- `make purge-localstack && make up-localstack` → Reset everything (clears data)

### Localstack - Query
- `make queues-localstack` → List all queues
- `make topics-localstack` → List all topics

---

## 📝 Important Notes

- ⚠️ **Production**: Comment out LocalStack URLs in `.env` when using real AWS SQS
- 💾 **Persistence**: Data is saved in `localstack/volume/` (gitignored)
- 🔄 **Bootstrap**: Resources are created automatically on each startup
- 🐳 **Docker**: Requires access to Docker socket (`/var/run/docker.sock`)

---

## 📚 References

- 📘 [LocalStack Docs](https://docs.localstack.cloud/)  
- 📘 [AWS CLI - SQS](https://docs.aws.amazon.com/cli/latest/reference/sqs/index.html)  
- 📘 [AWS CLI - SNS](https://docs.aws.amazon.com/cli/latest/reference/sns/index.html)  
- 📘 [AWS SDK v3 (Node.js)](https://docs.aws.amazon.com/AWSJavaScriptSDK/v3/latest/)  
- 📘 [LocalStack + AWS SDK Examples](https://docs.localstack.cloud/user-guide/integrations/sdks/)  

---

## ✅ Summary

- Start LocalStack with `make up-localstack`  
- Configure queues/topics via JSON or `awslocal`  
- Consume in backend with `AWS_ENDPOINT=http://localhost:4566`  
- All developers have a standardized environment, but flexible to create their own queues.
