# Logging Helm Chart

Helm chart для разворачивания стека централизованного сбора логов в Kubernetes:

**Fluent Bit → Kafka → Data Prepper → OpenSearch (внешний)**

## Содержание

- [Архитектура](#архитектура)
- [Требования](#требования)
- [Быстрый старт](#быстрый-старт)
- [Конфигурация](#конфигурация)
- [Сценарии развёртывания](#сценарии-развёртывания)
- [Кастомизация парсинга логов](#кастомизация-парсинга-логов)
- [Мониторинг](#мониторинг)
- [Обновление и удаление](#обновление-и-удаление)

---

## Архитектура

```
┌────────────────────────────────────────────────────────────────┐
│ Kubernetes Cluster                                             │
│                                                                │
│  ┌─────────────┐    ┌─────────────────────────┐               │
│  │  Fluent Bit │    │         Kafka            │               │
│  │ (DaemonSet) │───▶│  3 брокера + Zookeeper   │               │
│  │  все ноды   │    │     топик: k8s-logs      │               │
│  └─────────────┘    └───────────┬─────────────┘               │
│                                 │                              │
│                     ┌───────────▼─────────────┐               │
│                     │      Data Prepper        │               │
│                     │    2-3 реплики           │               │
│                     │  парсинг + обогащение    │               │
│                     └───────────┬─────────────┘               │
└─────────────────────────────────┼──────────────────────────────┘
                                  │
                      ┌───────────▼─────────────┐
                      │  OpenSearch (внешний)    │
                      │  индекс: k8s-logs-       │
                      │  <namespace>-yyyy.MM.dd  │
                      └─────────────────────────┘
```

| Компонент | Образ | Версия |
|-----------|-------|--------|
| Fluent Bit | `fluent/fluent-bit` | 3.1.4 |
| Kafka | `bitnami/kafka` | 3.7.0 |
| Zookeeper | `bitnami/zookeeper` | 3.9.2 |
| Data Prepper | `opensearchproject/data-prepper` | 2.8.0 |

---

## Требования

- Kubernetes >= 1.21
- Helm >= 3.8
- Внешний кластер OpenSearch (доступный из кластера Kubernetes)
- StorageClass с поддержкой динамического provisioning (для Kafka и Zookeeper PVC)

---

## Быстрый старт

### 1. Установка с настройками по умолчанию

```bash
helm install logging . \
  --set opensearch.hosts[0]="https://your-opensearch:9200" \
  --set opensearch.username="admin" \
  --set opensearch.password="your-password"
```

Чарт создаст namespace `logging` и задеплоит весь стек.

### 2. Проверка установки

```bash
# Проверить статус всех подов
kubectl get pods -n logging

# Ожидаемый результат:
# fluent-bit-xxxxx          1/1  Running   (по одному на каждой ноде)
# kafka-0                   1/1  Running
# kafka-1                   1/1  Running
# kafka-2                   1/1  Running
# zookeeper-0               1/1  Running
# zookeeper-1               1/1  Running
# zookeeper-2               1/1  Running
# data-prepper-xxxxx        1/1  Running
# data-prepper-xxxxx        1/1  Running
```

### 3. Установка с кастомным values файлом

```bash
helm install logging . -f my-values.yaml
```

---

## Конфигурация

Все параметры перечислены в `values.yaml`. Ниже описаны ключевые блоки.

### OpenSearch (обязательно)

```yaml
opensearch:
  hosts:
    - "https://opensearch.example.com:9200"
  username: "admin"
  password: "changeme"                # Передавайте через --set, не коммитьте в git
  insecureDisableVerification: false  # true — отключить проверку TLS сертификата
  indexPrefix: "k8s-logs"            # Префикс для имён индексов
```

Итоговый формат индекса: `k8s-logs-<namespace>-yyyy.MM.dd`

### Fluent Bit

```yaml
fluentBit:
  logLevel: info              # error, warn, info, debug, trace
  multilineEnabled: true      # Поддержка многострочных логов (stacktrace и т.п.)
  bufferChunkSize: "512k"
  bufferMaxSize: "5m"
  excludeNamespaces: ""       # Regex исключения неймспейсов, например: "kube-system,monitoring"
  resources:
    requests:
      cpu: 100m
      memory: 128Mi
    limits:
      cpu: 500m
      memory: 256Mi
```

### Kafka

```yaml
kafka:
  enabled: true          # false — использовать внешний Kafka
  replicaCount: 3
  topic: "k8s-logs"
  topicPartitions: 6
  topicReplicationFactor: 3
  retentionMs: "604800000"  # Хранение логов: 7 дней
  storage:
    size: 20Gi
    storageClassName: ""   # Пустая строка — использовать StorageClass по умолчанию
  jvmOptions: "-Xms512m -Xmx1g"
  resources:
    requests:
      cpu: 500m
      memory: 1Gi
    limits:
      cpu: 2000m
      memory: 2Gi
```

### Data Prepper

```yaml
dataPrepper:
  enabled: true
  replicaCount: 2
  workers: 4          # Количество воркеров обработки
  batchSize: 125      # Размер батча при отправке в OpenSearch
  jvmOptions: "-Xms512m -Xmx1g"
  resources:
    requests:
      cpu: 500m
      memory: 1Gi
    limits:
      cpu: 2000m
      memory: 2Gi
```

---

## Сценарии развёртывания

### Полный стек (по умолчанию)

Kafka, Zookeeper и Data Prepper разворачиваются внутри кластера.

```bash
helm install logging . \
  --set opensearch.hosts[0]="https://opensearch.example.com:9200" \
  --set opensearch.password="secret"
```

### Production-развёртывание

Используйте `values-production.yaml` для повышенных ресурсов и пропускной способности:

- Kafka: увеличено хранилище (50Gi), SSD StorageClass, 9 партиций, JVM heap 2Gi
- Zookeeper: увеличено хранилище (10Gi), SSD StorageClass
- Data Prepper: 3 реплики, 8 воркеров, батч 250
- Fluent Bit: увеличены лимиты ресурсов

```bash
helm install logging . \
  -f values.yaml \
  -f values-production.yaml \
  --set opensearch.hosts[0]="https://opensearch.example.com:9200" \
  --set opensearch.password="secret"
```

> **Важно:** в `values-production.yaml` укажите реальный адрес OpenSearch и настройки StorageClass (`fast-ssd`) вашего кластера.

### Внешний Kafka

Если Kafka уже развёрнут отдельно:

```bash
helm install logging . \
  --set kafka.enabled=false \
  --set kafka.external.bootstrapServers="kafka.example.com:9092" \
  --set opensearch.hosts[0]="https://opensearch.example.com:9200" \
  --set opensearch.password="secret"
```

### Без Data Prepper

Fluent Bit и Kafka разворачиваются внутри кластера, обработка и отправка в OpenSearch — внешняя:

```bash
helm install logging . \
  --set dataPrepper.enabled=false \
  --set opensearch.password="secret"
```

### Внешний доступ к Kafka (NodePort)

Для подключения внешних продюсеров/консьюмеров к Kafka:

```bash
helm install logging . \
  --set kafka.externalAccess.enabled=true \
  --set kafka.externalAccess.type=NodePort \
  --set kafka.externalAccess.nodePorts[0]=32090 \
  --set kafka.externalAccess.nodePorts[1]=32091 \
  --set kafka.externalAccess.nodePorts[2]=32092 \
  --set opensearch.password="secret"
```

### Внешний доступ к Kafka (LoadBalancer)

```bash
helm install logging . \
  --set kafka.externalAccess.enabled=true \
  --set kafka.externalAccess.type=LoadBalancer \
  --set opensearch.password="secret"
```

---

## Кастомизация парсинга логов

### Исключить поды из сбора логов

Добавьте аннотацию к поду:

```yaml
annotations:
  fluent-bit.io/exclude: "true"
```

### Указать парсер для конкретного пода

```yaml
annotations:
  fluent-bit.io/parser: nginx
```

### Исключить неймспейс

```yaml
fluentBit:
  excludeNamespaces: "kube-system,monitoring"
```

### Добавить кастомный парсер

```yaml
fluentBit:
  extraParsers:
    - name: my-app-parser
      format: regex
      regex: '^(?<time>[^ ]+) (?<level>[^ ]+) (?<message>.+)$'
      timeKey: time
      timeFormat: "%Y-%m-%dT%H:%M:%S.%L"
```

### Добавить парсер многострочных логов (Java stacktrace)

```yaml
fluentBit:
  multilineParsers:
    - name: java-multiline
      type: regex
      flushTimeout: 1000
      rules:
        - state: start_state
          regex: '/^(\d{4}-\d{2}-\d{2})/'
          nextState: java_after_start
        - state: java_after_start
          regex: '/^(\s+at)/'
          nextState: java_after_start
```

### Lua-скрипт для кастомной фильтрации

```yaml
fluentBit:
  luaScripts:
    filter.lua: |
      function filter(tag, timestamp, record)
        if record["level"] == "DEBUG" then
          return -1, 0, 0  -- отбросить DEBUG логи
        end
        return 1, timestamp, record
      end
  extraFilters: |
    [FILTER]
        Name    lua
        Match   *
        script  /fluent-bit/scripts/filter.lua
        call    filter
```

---

## Мониторинг

Fluent Bit предоставляет HTTP endpoint для метрик и health-check:

```bash
# Проверить health
kubectl exec -n logging daemonset/logging-fluent-bit -- \
  wget -qO- http://localhost:2020/api/v1/health

# Посмотреть метрики (Prometheus формат)
kubectl exec -n logging daemonset/logging-fluent-bit -- \
  wget -qO- http://localhost:2020/api/v1/metrics/prometheus
```

Data Prepper доступен на порту 4900:

```bash
# Список активных pipeline
kubectl exec -n logging deploy/logging-data-prepper -- \
  wget -qO- http://localhost:4900/list
```

---

## Обновление и удаление

### Обновить конфигурацию

```bash
helm upgrade logging . \
  -f values.yaml \
  --set opensearch.password="new-password"
```

### Откатить на предыдущую версию

```bash
helm rollback logging 1
```

### Удалить чарт

```bash
helm uninstall logging
```

> **Внимание:** PersistentVolumeClaims для Kafka и Zookeeper **не удаляются** автоматически при `helm uninstall`. Чтобы удалить данные:
> ```bash
> kubectl delete pvc -n logging -l app.kubernetes.io/instance=logging
> ```
