# Kubernetes Pod Log Monitoring with Regex Filtering

## Overview

This use case demonstrates how to collect log files from specific pods in a target Kubernetes namespace using the OpenTelemetry Collector deployed as a **DaemonSet**. Log entries are filtered with regex patterns to capture only meaningful events (errors, warnings, exceptions), enriched with Kubernetes metadata, and forwarded to the Instana Agent or Instana backend. The resulting log stream can be visualised in Instana custom dashboards and trigger smart alerts.

**Key Features:**
- Target a specific namespace, pod name prefix, and container name
- Read container log files directly from the Kubernetes node host path (`/var/log/pods/`)
- Parse CRI/containerd JSON log envelope automatically
- Apply regex filter to capture only relevant log entries
- Extract structured fields (`request_id`, `trace_id`, `user_id`) with secondary regex parsers
- Enrich every record with standard `k8s.*` semantic-convention attributes
- Send filtered logs to Instana Agent (sidecar or node-local) via OTLP HTTP
- Create custom dashboards and smart alerts in Instana UI

## Prerequisites

### Kubernetes Requirements
- Kubernetes 1.20+ with containerd or CRI-O runtime (log files at `/var/log/pods/`)
- `kubectl` access with permission to create DaemonSets and ClusterRoles
- The target namespace, pod name prefix, and container name identified in advance

### Instana Requirements
- Instana Agent Key
- Instana OTLP HTTP endpoint (Agent on the same node, or Instana backend `https://<host>:4318`)
- Network connectivity from each node to the endpoint on port 4318

### Tools
- OpenTelemetry Collector Contrib image `ghcr.io/open-telemetry/opentelemetry-collector-releases/opentelemetry-collector-contrib:0.104.0` or later

## Architecture

```
┌──────────────────────────────────────────────────────────────────────────────┐
│  Kubernetes Node                                                             │
│                                                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐    │
│  │  Target Pod  (namespace: <target-namespace>)                         │    │
│  │  Container: <target-container>                                       │    │
│  │                                                                      │    │
│  │   stdout/stderr ──► /var/log/pods/<ns>_<pod>_<uid>/<ctr>/<n>.log   │    │
│  └──────────────────────────────────────────────────────────────────────┘    │
│               │                                                              │
│               │ hostPath mount                                               │
│               ▼                                                              │
│  ┌──────────────────────────────────────────────────────────────────────┐    │
│  │  OTel Collector DaemonSet Pod                                        │    │
│  │                                                                      │    │
│  │  1. Filelog Receiver                                                 │    │
│  │     - Glob: /var/log/pods/<ns>_<prefix>*_*/<ctr>/*.log              │    │
│  │     - Parse CRI JSON envelope                                        │    │
│  │     - Regex filter: keep ERROR/WARN/CRITICAL/FATAL/EXCEPTION        │    │
│  │     - Extract request_id, trace_id, user_id                         │    │
│  │     - Parse K8s metadata from file path                              │    │
│  │                                                                      │    │
│  │  2. Processors                                                       │    │
│  │     - memory_limiter → batch → resource → attributes                │    │
│  │                                                                      │    │
│  │  3. OTLP HTTP Exporter                                               │    │
│  │     - Endpoint: Instana Agent or backend :4318                       │    │
│  │     - Header: x-instana-key                                          │    │
│  └──────────────────────────────────────────────────────────────────────┘    │
└──────────────────────────────────────────────────────────────────────────────┘
                                       │
                                       │ OTLP / HTTP  port 4318
                                       ▼
                    ┌──────────────────────────────────┐
                    │  Instana Agent / Backend         │
                    │                                  │
                    │  - Log ingestion & indexing      │
                    │  - Analytics & search            │
                    │  - Custom dashboards             │
                    │  - Smart alerts                  │
                    └──────────────────────────────────┘
```

## Configuration Details

### Filelog Receiver — Targeting Pods

Kubernetes writes container stdout/stderr to the node file system under:

```
/var/log/pods/<namespace>_<pod-name>_<pod-uid>/<container-name>/<rotation-index>.log
```

The glob pattern in the receiver uses this path convention:

```yaml
receivers:
  filelog:
    include:
      # Match all pods in <target-namespace> whose name starts with <target-pod-prefix>
      - /var/log/pods/<target-namespace>_<target-pod-prefix>*_*/<target-container>/*.log
    start_at: end   # tail mode; use "beginning" to ingest historical logs
    include_file_path: true
```

**Examples:**

| Target | Pattern |
|--------|---------|
| All pods in `production` namespace, any container | `/var/log/pods/production_*_*/*/*.log` |
| Pods prefixed `payment-service` in `production`, container `app` | `/var/log/pods/production_payment-service*_*/app/*.log` |
| Single pod (exact name) in `staging` | `/var/log/pods/staging_myapp-7d8f9b-xkzp4_*/app/*.log` |

### CRI JSON Parsing

Container runtimes wrap each log line in a JSON envelope. The operators strip it
before applying the regex filter:

```yaml
operators:
  # Parse the CRI envelope: {"log":"...\n","stream":"stdout","time":"..."}
  - type: json_parser
    timestamp:
      parse_from: attributes.time
      layout: '%Y-%m-%dT%H:%M:%S.%fZ'

  # Move the inner log message to the record body
  - type: move
    from: attributes.log
    to: body
```

### Regex Filter

The filter operator keeps only log lines matching the pattern.  
**The `filter` operator drops records where the expression is `true`**, so use `not matches` to invert logic:

```yaml
  # Drop lines that do NOT match → keep lines that DO match
  - type: filter
    expr: 'body not matches "(?i)(ERROR|WARN|CRITICAL|FATAL|EXCEPTION|<your-filter-regex>)"'
```

Common filter patterns:

| Goal | `expr` value |
|------|-------------|
| Errors and above | `'body not matches "(?i)(ERROR\|CRITICAL\|FATAL)"'` |
| Java exceptions | `'body not matches "(Exception\|Error):"'` |
| HTTP 5xx | `'body not matches "HTTP/[0-9.]+ 5[0-9]{2}"'` |
| Custom keyword | `'body not matches "PAYMENT_FAILED\|ORDER_TIMEOUT"'` |

### Kubernetes Metadata Extraction

File path metadata is parsed via regex and promoted to OTel semantic conventions:

```yaml
  - type: regex_parser
    regex: '/var/log/pods/(?P<k8s_namespace>[^_]+)_(?P<k8s_pod_name>[^_]+)_(?P<k8s_pod_uid>[^/]+)/(?P<k8s_container_name>[^/]+)/\d+\.log'
    parse_from: attributes["log.file.path"]
    parse_to: attributes
```

After the `attributes` processor renames these fields the final record carries:

| Attribute | Description |
|-----------|-------------|
| `k8s.namespace.name` | Kubernetes namespace |
| `k8s.pod.name` | Pod name |
| `k8s.container.name` | Container name |
| `k8s.node.name` | Node name (from env var) |
| `service.name` | Logical service name |
| `deployment.environment` | Environment (production / staging) |

### Exporter — Sending to Instana

```yaml
exporters:
  otlphttp/instana:
    endpoint: "${env:INSTANA_OTEL_ENDPOINT_HTTP:-http://localhost:4318}"
    headers:
      x-instana-key: "${env:INSTANA_KEY}"
      x-instana-host: "${env:K8S_NODE_NAME}"
    tls:
      insecure_skip_verify: true   # set to false and provide ca_file in production
```

Two deployment models:

| Model | `INSTANA_OTEL_ENDPOINT_HTTP` | Notes |
|-------|------------------------------|-------|
| **Instana Agent on each node** | `http://instana-agent.instana-agent:4318` (K8s service) | Recommended — agent handles buffering |
| **Direct to Instana backend** | `https://<your-instana-host>:4318` | No agent required; set `insecure_skip_verify: false` |

## Deployment

### Step 1 — Create Namespace and RBAC

```bash
kubectl create namespace otel-collector

# ClusterRole to read pod/node metadata (optional; needed if you add k8s_attributes processor later)
kubectl apply -f - <<EOF
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: otel-collector-logs
rules:
  - apiGroups: [""]
    resources: ["nodes", "pods", "namespaces"]
    verbs: ["get", "list", "watch"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: otel-collector-logs
subjects:
  - kind: ServiceAccount
    name: otel-collector
    namespace: otel-collector
roleRef:
  kind: ClusterRole
  name: otel-collector-logs
  apiGroup: rbac.authorization.k8s.io
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: otel-collector
  namespace: otel-collector
EOF
```

### Step 2 — Create ConfigMap from collector-config.yaml

Edit `collector-config.yaml` first:
1. Replace `<target-namespace>` with your namespace (e.g. `production`)
2. Replace `<target-pod-prefix>` with your pod name prefix (e.g. `payment-service`)
3. Replace `<target-container>` with your container name (e.g. `app`)
4. Replace `<your-filter-regex>` with your custom keyword pattern (or remove it)

```bash
# Apply the edited config as a ConfigMap
kubectl create configmap otel-collector-config \
  --from-file=collector-config.yaml \
  --namespace otel-collector
```

### Step 3 — Create Secret for Instana Key

```bash
kubectl create secret generic instana-credentials \
  --from-literal=instana-key=<your-instana-agent-key> \
  --namespace otel-collector
```

### Step 4 — Deploy DaemonSet

```yaml
# daemonset.yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: otel-collector
  namespace: otel-collector
spec:
  selector:
    matchLabels:
      app: otel-collector
  template:
    metadata:
      labels:
        app: otel-collector
    spec:
      serviceAccountName: otel-collector
      tolerations:
        - key: node-role.kubernetes.io/master
          effect: NoSchedule
        - key: node-role.kubernetes.io/control-plane
          effect: NoSchedule
      containers:
        - name: otel-collector
          image: ghcr.io/open-telemetry/opentelemetry-collector-releases/opentelemetry-collector-contrib:0.104.0
          args: ["--config=/etc/otelcol/collector-config.yaml"]
          env:
            - name: K8S_NODE_NAME
              valueFrom:
                fieldRef:
                  fieldPath: spec.nodeName
            - name: INSTANA_KEY
              valueFrom:
                secretKeyRef:
                  name: instana-credentials
                  key: instana-key
            - name: INSTANA_OTEL_ENDPOINT_HTTP
              value: "http://instana-agent.instana-agent:4318"
            - name: K8S_SERVICE_NAME
              value: "payment-service"
            - name: ENVIRONMENT
              value: "production"
          volumeMounts:
            - name: config
              mountPath: /etc/otelcol
            - name: varlogpods
              mountPath: /var/log/pods
              readOnly: true
          resources:
            limits:
              memory: 512Mi
              cpu: 200m
            requests:
              memory: 128Mi
              cpu: 50m
          livenessProbe:
            httpGet:
              path: /health
              port: 13133
            initialDelaySeconds: 10
            periodSeconds: 30
      volumes:
        - name: config
          configMap:
            name: otel-collector-config
        - name: varlogpods
          hostPath:
            path: /var/log/pods
            type: Directory
```

```bash
kubectl apply -f daemonset.yaml
```

### Step 5 — Verify Deployment

```bash
# Check DaemonSet status
kubectl rollout status daemonset/otel-collector -n otel-collector

# Check pods are running on each node
kubectl get pods -n otel-collector -o wide

# Stream collector logs from one pod
kubectl logs -n otel-collector -l app=otel-collector -f --tail=50

# Check health endpoint via port-forward
kubectl port-forward -n otel-collector daemonset/otel-collector 13133:13133
curl http://localhost:13133
```

## Testing

### Generate Test Log Entries

Exec into the target pod and write test lines that match the filter:

```bash
# Replace with your actual namespace / pod name / container
TARGET_NS="<target-namespace>"
TARGET_POD=$(kubectl get pod -n $TARGET_NS -l app=<target-pod-prefix> -o jsonpath='{.items[0].metadata.name}')

kubectl exec -n $TARGET_NS $TARGET_POD -c <target-container> -- \
  sh -c 'echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) ERROR Database connection failed request_id=req-001 user_id=alice"'

kubectl exec -n $TARGET_NS $TARGET_POD -c <target-container> -- \
  sh -c 'echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) CRITICAL OutOfMemoryError: Java heap space trace_id=abc123"'

# This INFO line should be filtered out — it will NOT appear in Instana
kubectl exec -n $TARGET_NS $TARGET_POD -c <target-container> -- \
  sh -c 'echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) INFO Application started successfully"'
```

### Confirm in Collector Output

```bash
# Debug exporter prints matched records to stdout
kubectl logs -n otel-collector -l app=otel-collector | grep -E "ERROR|CRITICAL|FATAL"
```

### Verify in Instana UI

1. **Open Analytics → Logs**
2. In the search bar enter: `service.name:<your-service-name>`
3. Confirm log records appear with the following attributes:
   - `k8s.pod.name` — correct pod name
   - `k8s.namespace.name` — correct namespace
   - `k8s.container.name` — correct container
   - `level` — ERROR / WARN / CRITICAL / FATAL
   - `request_id`, `trace_id`, `user_id` (when present in the log line)

## Instana Custom Dashboard

After logs are flowing into Instana, create a dashboard to visualise them:

### Step 1 — Open Dashboard Editor

1. Go to **Dashboards** in the left navigation.
2. Click **+ New Dashboard**, give it a name (e.g. `K8s Pod Error Logs`).

### Step 2 — Add Widgets

**Widget 1 — Error Log Count Timeline**
- Type: **Time Series**
- Data source: **Logs**
- Query: `service.name:<your-service-name> AND level:(ERROR OR CRITICAL OR FATAL)`
- Aggregation: `count`
- Purpose: Spot error spikes over time

**Widget 2 — Log Count by Level**
- Type: **Bar Chart**
- Data source: **Logs**
- Query: `service.name:<your-service-name>`
- Group by: `level`
- Purpose: Compare volume across severity levels

**Widget 3 — Top Pods with Errors**
- Type: **Top List**
- Data source: **Logs**
- Query: `service.name:<your-service-name> AND level:(ERROR OR CRITICAL OR FATAL)`
- Group by: `k8s.pod.name`
- Metric: `count`
- Purpose: Identify which pods produce the most errors

**Widget 4 — Recent Error Log Table**
- Type: **Log Table**
- Data source: **Logs**
- Query: `service.name:<your-service-name> AND level:(ERROR OR CRITICAL OR FATAL)`
- Columns: `timestamp`, `k8s.pod.name`, `level`, `body`
- Sort: `timestamp DESC`
- Purpose: Quick inspection of the latest error messages

### Step 3 — Save and Share

Click **Save** and optionally set the dashboard as a team favourite.

## Instana Smart Alerts

### Alert 1 — High Error Rate

1. Go to **Settings → Alerts → + New Alert**.
2. **Alert Type**: Log-based alert.
3. **Name**: `K8s Pod High Error Rate — <service-name>`.
4. **Query**: `service.name:<your-service-name> AND level:(ERROR OR CRITICAL OR FATAL)`.
5. **Condition**:
   - Metric: Log event count
   - Aggregation window: `5 minutes`
   - Threshold: `Count > 20`
6. **Alert channel**: Configure email, Slack, PagerDuty, or webhook.
7. Click **Save**.

### Alert 2 — FATAL Log Detected

1. **Name**: `K8s Pod FATAL Error — <service-name>`.
2. **Query**: `service.name:<your-service-name> AND level:FATAL`.
3. **Condition**:
   - Metric: Log event count
   - Aggregation window: `1 minute`
   - Threshold: `Count >= 1` (any FATAL triggers immediately)
4. **Severity**: Critical.
5. Click **Save**.

### Alert 3 — Sudden Log Volume Spike

1. **Name**: `K8s Pod Log Spike — <service-name>`.
2. **Query**: `service.name:<your-service-name>`.
3. **Condition**:
   - Metric: Log event count
   - Use **Dynamic Threshold** (anomaly detection)
   - Sensitivity: Medium
4. Purpose: Detects unusual bursts even without fixed thresholds.
5. Click **Save**.

## Troubleshooting

### No Logs Appearing in Instana

**Verify the file path glob is correct:**
```bash
# SSH onto a node and check the actual pod log paths
ls /var/log/pods/ | grep <target-namespace>
```

**Check the collector can access the files:**
```bash
kubectl exec -n otel-collector <collector-pod> -- \
  ls /var/log/pods/<target-namespace>_<pod-name>_<pod-uid>/<container>/
```

**Check collector pod logs for pipeline errors:**
```bash
kubectl logs -n otel-collector <collector-pod> | grep -i error
```

### Regex Filter Drops Too Many / Too Few Logs

Enable debug logging temporarily:

```yaml
service:
  telemetry:
    logs:
      level: debug
```

Test the filter expression against a sample line using the
[Expr playground](https://expr-lang.org/docs/language-definition) or collector's
`--dry-run` flag.

### CRI JSON Parse Failure

If the runtime is Docker (not containerd) the log format is different:
```
<timestamp> <stream> <flags> <message>
```
Replace the `json_parser` operator with:

```yaml
- type: regex_parser
  regex: '^(?P<time>[^ ]+) (?P<stream>stdout|stderr) (?P<flags>[^ ]*) (?P<log>.*)$'
  timestamp:
    parse_from: attributes.time
    layout: '%Y-%m-%dT%H:%M:%S.%fZ'
```

### High Memory / CPU on Collector

Reduce scope or adjust resource limits:

```yaml
processors:
  memory_limiter:
    limit_mib: 256    # reduce from 512
    spike_limit_mib: 64
  batch:
    send_batch_size: 512   # reduce from 1024
```

Also consider narrowing the `include` glob to fewer pods.

## References

- [OpenTelemetry Filelog Receiver](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/filelogreceiver)
- [Stanza Log Operators](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/pkg/stanza/docs/operators)
- [Filter Operator](https://github.com/open-telemetry/opentelemetry-collector-contrib/blob/main/pkg/stanza/docs/operators/filter.md)
- [Regex Parser Operator](https://github.com/open-telemetry/opentelemetry-collector-contrib/blob/main/pkg/stanza/docs/operators/regex_parser.md)
- [OTel Collector DaemonSet on Kubernetes](https://opentelemetry.io/docs/collector/deployment/agent/)
- [Kubernetes Semantic Conventions](https://opentelemetry.io/docs/specs/semconv/resource/k8s/)
- [Instana Log Monitoring](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-monitoring-logs)
- [Instana Custom Dashboards](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-custom-dashboards)
- [Instana Smart Alerts](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-smart-alerts)
