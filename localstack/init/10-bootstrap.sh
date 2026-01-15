#!/usr/bin/env bash
set -euo pipefail

echo "[bootstrap] iniciando bootstrap de SQS/SNS..."

# --- ensure_jq: instala jq se não existir (compatível com Debian/Alpine/RHEL)
if ! command -v jq >/dev/null 2>&1; then
  echo "[bootstrap] jq não encontrado, instalando..."
  if command -v apt-get >/dev/null 2>&1; then
    apt-get update -y && apt-get install -y jq >/dev/null
  elif command -v apk >/dev/null 2>&1; then
    apk add --no-cache jq >/dev/null
  elif command -v yum >/dev/null 2>&1; then
    yum install -y jq >/dev/null
  else
    echo "[bootstrap] ERRO: não foi possível instalar jq neste ambiente"
    exit 1
  fi
fi

REGION="${AWS_DEFAULT_REGION:-us-east-1}"

# --- SQS: criar filas
if [[ -f "/etc/localstack/init/ready.d/queues.json" ]]; then
  echo "[bootstrap] criando filas SQS a partir de queues.json"
  jq -c '.queues[]' /etc/localstack/init/ready.d/queues.json | while read -r q; do
    NAME=$(echo "$q" | jq -r '.name')
    ATTR_JSON=$(echo "$q" | jq -c '.attributes // {}')

    # Dica: log resumido
    echo "  - garantindo fila: $NAME (attrs: $ATTR_JSON)"

    # Passe atributos como JSON (forma aceita pelo AWS CLI v2)
    awslocal sqs create-queue \
      --queue-name "$NAME" \
      --attributes "$ATTR_JSON" >/dev/null || {
        echo "  ! falha ao criar fila: $NAME"
      }
  done
else
  echo "[bootstrap] queues.json não encontrado (ok, pulando SQS)"
fi

# --- SNS: criar tópicos
if [[ -f "/etc/localstack/init/ready.d/topics.json" ]]; then
  echo "[bootstrap] criando tópicos SNS a partir de topics.json"
  jq -r '.topics[].name' /etc/localstack/init/ready.d/topics.json | while read -r t; do
    [[ -z "$t" ]] && continue
    echo "  - garantindo tópico: $t"
    awslocal sns create-topic --name "$t" >/dev/null
  done
else
  echo "[bootstrap] topics.json não encontrado (ok, pulando SNS)"
fi

# --- SNS: subscriptions (opcional)
if [[ -f "/etc/localstack/init/ready.d/subscriptions.json" ]]; then
  echo "[bootstrap] criando subscriptions SNS a partir de subscriptions.json"
  jq -c '.subscriptions[]' /etc/localstack/init/ready.d/subscriptions.json | while read -r s; do
    TOPIC=$(echo "$s" | jq -r '.topic')
    PROTOCOL=$(echo "$s" | jq -r '.protocol')
    ENDPOINT=$(echo "$s" | jq -r '.endpoint')

    TOPIC_ARN=$(awslocal sns list-topics \
      --query "Topics[?ends_with(TopicArn, ':${TOPIC}')].TopicArn | [0]" --output text)
    if [[ "$TOPIC_ARN" != "None" && -n "$TOPIC_ARN" ]]; then
      echo "  - assinando ${TOPIC} (${PROTOCOL} -> ${ENDPOINT})"
      awslocal sns subscribe --topic-arn "$TOPIC_ARN" --protocol "$PROTOCOL" --notification-endpoint "$ENDPOINT" >/dev/null
    else
      echo "  ! tópico não encontrado: $TOPIC"
    fi
  done
fi

echo "[bootstrap] pronto ✅"
