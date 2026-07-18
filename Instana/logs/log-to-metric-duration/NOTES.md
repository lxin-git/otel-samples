# Log-to-Metric Duration Calculation: Technical Limitations and Approach

## Use Case Overview

This use case aims to consume structured OTLP log records emitted by IBM Sterling Control Center,
calculate per-step execution duration for each workflow process, and export the results as metrics to Instana.

### Input Log Structure

Each workflow process emits a sequence of log records sharing the same `processId`:

| Event | `body` | Key Attributes |
|-------|--------|----------------|
| Process start | `Process started` | `processId`, `WF.NAME` |
| Step start | `Process step started` | `processId`, `stepName`, `WF.NAME` |
| Step end | `Process step ended` | `processId`, `stepName`, `WF.NAME` |
| Process end | `Process ended` | `processId`, `WF.NAME` |

### Desired Output Metrics

- `process.step.duration_ms` — duration between `Process step started` and `Process step ended`, labeled by `processId`, `stepName`, `wf_name`
- `process.total.duration_ms` — duration between `Process started` and `Process ended`, labeled by `processId`, `wf_name`

Duration is calculated as the difference of `observedTimeUnixNano` between the matching start and end records.
Note: `timeUnixNano` is **not usable** for this calculation — all records within the same batch share an identical `timeUnixNano` value set by the upstream system.

---

## Core Technical Limitation: OTel Collector Cannot Perform Stateful Joins

### The Problem

The fundamental challenge here is **not** about epoch time conversion or arithmetic. Those are straightforward once the data is available.

The real blocker is that **the OpenTelemetry Collector processing model is stateless by design**:

- Every log record is processed independently as it flows through the pipeline.
- No built-in processor (`transform`, `attributes`, `filter`, `batch`, `groupbyattrs`, etc.) maintains state across records.
- The OTTL (OpenTelemetry Transformation Language) used in the `transform` processor has no mechanism to read or write state that persists between individual log records.
- There is no native key-value store, in-memory cache, or file-backed state available to pipeline processors.

To calculate `step duration`, the Collector would need to:
1. Receive a `Process step started` record and **store** its `observedTimeUnixNano` keyed by `(processId, stepName)`.
2. Later receive the matching `Process step ended` record, **retrieve** the stored timestamp, compute the difference, and emit a metric.

This is a **stateful stream join** — a pattern that OTel Collector's architecture explicitly does not support in its native configuration.

### What Does Not Work

| Approach | Why It Fails |
|----------|-------------|
| `transform` processor (OTTL) | Stateless; no cross-record memory |
| `groupbyattrs` processor | Groups attributes onto a single record; does not join separate records |
| `batch` processor | Buffers for transmission efficiency; no join semantics |
| `filter` + `routing` connectors | Can split/route records; cannot correlate them |
| `spanmetricsconnector` | Works on Trace Spans, not Log Records; requires upstream to emit spans |

### What Would Work

The only viable approaches all require a component **outside** the standard OTel Collector pipeline:

#### Option 1: External Script with Direct Metric Push (Recommended for this use case)

A lightweight script (Python or Node.js) consumes the OTLP log data (from file or OTLP receiver),
performs the stateful join in memory keyed by `(processId, stepName)`,
computes durations, and pushes the resulting metrics directly to Instana via OTLP HTTP.

```
OTLP log file / stream
        │
        ▼
  [Python/Node script]
  - parse log records
  - stateful join by (processId, stepName)
  - compute duration_ms
        │
        ▼
  OTLP metric push → Instana backend
```

This is the approach documented and implemented in this use case.

#### Option 2: Vector `reduce` Transform

[Vector](https://vector.dev) is an open-source observability data pipeline that supports stateful aggregation
via its [`reduce` transform](https://vector.dev/docs/reference/configuration/transforms/reduce/).
It can group events by `processId` + `stepName`, flush when a `Process step ended` event is received,
and emit a computed duration metric to an OTLP sink.

#### Option 3: Custom OTel Connector (Go development required)

The OTel Collector Contrib project supports building custom `connector` components that can act as
both an exporter in one pipeline and a receiver in another, enabling stateful cross-record logic.
This requires Go development effort and is not a configuration-only solution.

---

## Implementation Decision

This use case implements **Option 1** (external script) as it:
- Requires no additional infrastructure components
- Is self-contained and easy to understand
- Directly addresses the stateful join requirement
- Can be extended to support streaming (OTLP receiver) with minimal changes

See [`collector-config.yaml`](./collector-config.yaml) for the OTel Collector configuration
(handles log ingestion and forwarding), and [`examples/`](./examples/) for the duration calculation script.
