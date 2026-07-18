# Log-to-Metric: Workflow Process Duration Calculation

## Overview

This use case demonstrates how to derive **execution duration metrics** from structured OTLP log records
emitted by workflow execution systems (e.g. IBM Sterling Control Center).

Each workflow process emits a sequence of log events — process start, step start, step end, process end —
all sharing the same `processId`. The goal is to calculate:

- **Per-step duration**: time elapsed between `Process step started` and `Process step ended` for each step
- **Total process duration**: time elapsed between `Process started` and `Process ended`

These duration values are then exported as OTLP metrics to Instana for dashboarding and alerting.

**Key Features:**
- Parse structured OTLP log records from a file written by an upstream OTel Collector
- Perform stateful join on `(processId, stepName)` to correlate start and end events
- Calculate duration from `observedTimeUnixNano` timestamps
- Export computed metrics to Instana via OTLP HTTP
- No modifications required to the upstream application or log format

## Prerequisites

### Software Requirements
- Python 3.8 or later
- `opentelemetry-exporter-otlp-proto-http` package
- `opentelemetry-sdk` package
- An upstream OTel Collector configured with a `file` exporter writing OTLP JSON logs

### Access Requirements
- Instana Agent Key
- Instana Backend Endpoint (OTLP HTTP, port 4318)
- Read access to the OTLP log file written by the upstream Collector

### Python Dependencies

```bash
pip install opentelemetry-sdk opentelemetry-exporter-otlp-proto-http
```

## Architecture

```
┌────────────────────────────────────────────────────────────────────┐
│  Upstream System (e.g. IBM Sterling Control Center)                │
│                                                                    │
│  Workflow Engine  ──OTLP──▶  OTel Collector  ──file──▶  logs.json │
└────────────────────────────────────────────────────────────────────┘
                                                          │
                                                          │ reads
                                                          ▼
┌────────────────────────────────────────────────────────────────────┐
│  Duration Calculation Script  (examples/log_to_metric.py)          │
│                                                                    │
│  1. Parse OTLP JSON log records                                    │
│  2. Extract: processId, stepName, wf_name, observedTimeUnixNano    │
│  3. Stateful join in memory keyed by (processId, stepName)         │
│     - on "Process step started": store start timestamp             │
│     - on "Process step ended":   compute duration, emit metric     │
│     - on "Process started":      store process start timestamp     │
│     - on "Process ended":        compute total duration, emit      │
│  4. Build OTLP metric (Gauge) with labels                          │
└──────────────────────────────────────┬─────────────────────────────┘
                                       │ OTLP/HTTP  port 4318
                                       ▼
                        ┌──────────────────────────┐
                        │  Instana Backend          │
                        │  - Metrics Storage        │
                        │  - Custom Dashboards      │
                        │  - Smart Alerts           │
                        └──────────────────────────┘
```

### Why Not a Native OTel Collector Processor?

The OTel Collector processing model is **stateless by design**: every log record is processed
independently. No built-in processor can store a timestamp from one record and retrieve it when
a later matching record arrives. This pattern — correlating two separate records by a shared key
— is a **stateful stream join**, which falls outside the Collector's native capabilities.

See [`NOTES.md`](./NOTES.md) for a detailed breakdown of what was evaluated and why each
native approach does not work.

## Input Log Format

The script expects OTLP JSON log records in the format produced by the OTel Collector `file` exporter.
Each line in the file is a complete JSON object. The following attributes are used:

| Attribute key | Type | Description |
|---------------|------|-------------|
| `processId` | int | Unique workflow process instance identifier |
| `stepName` | string | Name of the workflow step (absent on process-level events) |
| `WF.NAME` | string | Workflow definition name |
| `nodeType` | int | Node type identifier |
| `eventId` | int | Monotonically increasing event sequence number |
| `body.stringValue` | string | One of: `Process started`, `Process step started`, `Process step ended`, `Process ended` |
| `observedTimeUnixNano` | string | Nanosecond timestamp assigned by the Collector on ingestion — used for duration calculation |

> **Note:** `timeUnixNano` is **not** used for duration calculation. All log records within the
> same upstream batch share an identical `timeUnixNano` value set by the source system, making it
> unsuitable for measuring elapsed time. `observedTimeUnixNano` is unique per record and reflects
> actual ingestion order.

## Output Metrics

| Metric name | Unit | Labels |
|-------------|------|--------|
| `process.step.duration_ms` | milliseconds | `process_id`, `step_name`, `wf_name` |
| `process.total.duration_ms` | milliseconds | `process_id`, `wf_name` |

Both metrics are exported as OTLP **Gauge** data points.

## Configuration Details

### OTel Collector (Upstream — Log Forwarding)

The upstream Collector only needs to forward logs to a file. No special processing is required:

```yaml
exporters:
  file:
    path: /var/log/otel/process-logs.json   # script reads from this path

service:
  pipelines:
    logs:
      receivers: [otlp]
      processors: [memory_limiter, batch]
      exporters: [file]
```

### Script Configuration

Edit the constants at the top of [`examples/log_to_metric.py`](./examples/log_to_metric.py):

```python
LOG_FILE_PATH   = "/var/log/otel/process-logs.json"  # path to OTLP JSON log file
INSTANA_ENDPOINT = "https://<instana-backend-endpoint>:4318"  # OTLP HTTP endpoint
INSTANA_API_KEY  = "<your-instana-agent-key>"
```

## Deployment

### Step 1: Prepare the environment

```bash
# Install Python dependencies
pip install opentelemetry-sdk opentelemetry-exporter-otlp-proto-http

# Copy the script
cp examples/log_to_metric.py /opt/otel-scripts/log_to_metric.py
```

### Step 2: Configure the script

```bash
# Edit constants in the script
vi /opt/otel-scripts/log_to_metric.py
# Set LOG_FILE_PATH, INSTANA_ENDPOINT, INSTANA_API_KEY
```

### Step 3: Run the script

```bash
python3 /opt/otel-scripts/log_to_metric.py
```

To run continuously as a service, wrap it in a systemd unit or a cron job.

## Testing

### Run against the sample data

```bash
# Use the bundled sample OTLP log file
python3 examples/log_to_metric.py --file examples/sample-otlp-logs.json --dry-run
```

Expected output:

```
[process.step.duration_ms] processId=157553 stepName=Scheduler_FileGatewayReroute wf=FileGatewayReroute  duration=2.82 ms
[process.step.duration_ms] processId=157553 stepName=FilegatewayRerouteService    wf=FileGatewayReroute  duration=2.28 ms
[process.total.duration_ms] processId=157553 wf=FileGatewayReroute                                       duration=35.73 ms
[process.step.duration_ms] processId=157568 stepName=Scheduler_FileGatewayReroute wf=FileGatewayReroute  duration=2.60 ms
[process.step.duration_ms] processId=157568 stepName=FilegatewayRerouteService    wf=FileGatewayReroute  duration=2.46 ms
[process.total.duration_ms] processId=157568 wf=FileGatewayReroute                                       duration=41.01 ms
```

### Verify in Instana

1. Navigate to **Infrastructure → Custom Metrics** in the Instana UI
2. Search for metric name `process.step.duration_ms`
3. Confirm labels `process_id`, `step_name`, and `wf_name` are present
4. Create a dashboard widget with **Group by: step_name** to compare step durations

## Troubleshooting

### No metrics appearing in Instana

- Verify `INSTANA_ENDPOINT` uses port **4318** (OTLP HTTP), not 4317 (gRPC)
- Confirm the `x-instana-key` header value is correct
- Run with `--dry-run` to check parsing without sending data

### Duration values are zero or negative

- The script uses `observedTimeUnixNano`. Ensure the log file was produced by a real OTel Collector
  (not a manually constructed file where this field may be missing or identical across records)
- Check that `Process step started` arrives before `Process step ended` in the file

### Some steps missing from output

- A step only produces a metric when **both** its start and end records are present in the file
- If the file is truncated mid-process, incomplete pairs are silently skipped

## References

- [OTel Collector File Exporter](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/exporter/fileexporter)
- [OpenTelemetry Python SDK](https://opentelemetry-python.readthedocs.io/)
- [OTLP Exporter for Python](https://opentelemetry-python-contrib.readthedocs.io/en/latest/exporter/otlp/otlp.html)
- [Instana Custom Metrics](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-custom-metrics)
- [OTel Collector Stateless Processing — NOTES](./NOTES.md)
