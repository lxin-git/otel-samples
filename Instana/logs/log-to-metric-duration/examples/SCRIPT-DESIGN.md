# log_to_metric.py — Script Design Document

## Purpose

`log_to_metric.py` reads OTLP JSON log records written by an upstream OTel Collector `file` exporter,
performs a stateful join to correlate start/end events per workflow process step, computes execution
durations, and exports the results as OTLP metrics to Instana.

---

## Why a Script Instead of Native OTel Collector

The OTel Collector processing model is **stateless by design**. Every log record is processed
independently — no built-in processor can store a timestamp from one record and retrieve it when
a later matching record arrives. Duration calculation requires a **stateful stream join**, which
is outside the Collector's native capabilities.

See [`../NOTES.md`](../NOTES.md) for the full evaluation of native alternatives.

---

## Input Data

- **Format**: OTLP JSON, one `resourceLogs` object per line (produced by OTel Collector `fileexporter`)
- **Source file**: configurable via `LOG_FILE_PATH`
- **Key fields used**:

| Field path | Description |
|------------|-------------|
| `logRecords[].body.stringValue` | Event type: `Process started / step started / step ended / ended` |
| `logRecords[].observedTimeUnixNano` | Nanosecond timestamp assigned at ingestion — used for duration |
| `logRecords[].attributes[key=processId]` | Workflow process instance ID |
| `logRecords[].attributes[key=stepName]` | Step name (absent on process-level events) |
| `logRecords[].attributes[key=WF.NAME]` | Workflow definition name |

> `timeUnixNano` is **not used** — all records in the same upstream batch share an identical value.

---

## Output Metrics

Both metrics are OTLP **Gauge** data points pushed via OTLP HTTP to Instana.

| Metric name | Unit | Labels |
|-------------|------|--------|
| `process.step.duration_ms` | ms | `process_id`, `step_name`, `wf_name` |
| `process.total.duration_ms` | ms | `process_id`, `wf_name` |

---

## Core Mechanisms

### 1. Streaming File Read (no full-load)

The file is read **line by line** using a standard file iterator. The entire file is never loaded
into memory at once. This is safe for arbitrarily large files.

```python
with open(LOG_FILE_PATH, "r") as f:
    f.seek(last_offset)
    for line in f:
        process_line(line)
    new_offset = f.tell()
```

### 2. Offset Tracking and Persistence

On every poll cycle, the script records the **byte offset** of the last successfully processed
position and writes it to a state file (`.offset_state.json`). On the next cycle, it seeks
directly to that offset, reading only new content.

State file structure:
```json
{
  "offset": 102400,
  "inode": 8675309
}
```

The offset is updated **after** a line is fully processed and its metric is queued, not before.
This ensures that a crash mid-cycle causes the line to be re-processed on restart rather than
silently skipped.

### 3. File Rotation Detection

When the upstream `file` exporter rotates the log file (renames the old file, creates a new one),
the **inode number** of the path changes. The script detects this by comparing the current inode
against the saved value.

On rotation detected:
- Reset offset to `0`
- Update saved inode to the new file's inode
- Continue reading from the beginning of the new file

```python
current_inode = os.stat(LOG_FILE_PATH).st_ino
if current_inode != saved_state["inode"]:
    # file was rotated — start from beginning
    saved_state = {"offset": 0, "inode": current_inode}
```

### 4. Truncation Detection

If the file size is smaller than the saved offset, the file was truncated or replaced in-place.
Reset offset to `0` in this case.

```python
if os.path.getsize(LOG_FILE_PATH) < saved_state["offset"]:
    saved_state["offset"] = 0
```

### 5. Stateful Join (In-Memory)

Two dictionaries maintain state across poll cycles:

```python
# Key: (process_id, step_name)  →  Value: {"start_ns": int, "wf_name": str, "inserted_at": float}
pending_step_starts: dict = {}

# Key: process_id  →  Value: {"start_ns": int, "wf_name": str, "inserted_at": float}
pending_process_starts: dict = {}
```

Event handling logic:

| Event body | Action |
|------------|--------|
| `Process started` | Store in `pending_process_starts[process_id]` |
| `Process step started` | Store in `pending_step_starts[(process_id, step_name)]` |
| `Process step ended` | Look up matching entry in `pending_step_starts`, compute duration, enqueue metric, remove entry |
| `Process ended` | Look up matching entry in `pending_process_starts`, compute duration, enqueue metric, remove entry |

Unmatched entries (end without start) are logged as warnings and discarded.

### 6. State TTL Eviction (Memory Leak Prevention)

Entries in `pending_step_starts` and `pending_process_starts` that never receive a matching end
event (e.g. process aborted, log lost) would accumulate indefinitely. A TTL-based eviction runs
at the start of each poll cycle:

```python
PENDING_TTL_SECONDS = 300  # evict unmatched starts after 5 minutes

def evict_stale(pending: dict, max_age: int = PENDING_TTL_SECONDS):
    now = time.time()
    stale_keys = [k for k, v in pending.items() if now - v["inserted_at"] > max_age]
    for k in stale_keys:
        del pending[k]
    if stale_keys:
        logger.warning("Evicted %d stale pending entries", len(stale_keys))
```

### 7. Metric Batching and Async Push

Computed duration values are collected into a local list during the parse phase. Once the poll
cycle's file read is complete, all pending metrics are exported in a **single OTLP export call**
rather than one call per metric. This minimises HTTP round-trips to Instana.

The export call is submitted to a `ThreadPoolExecutor` so it does not block the next file read
cycle:

```python
executor = ThreadPoolExecutor(max_workers=2)

def flush_metrics(batch: list):
    if batch:
        executor.submit(export_metrics_to_instana, batch)
```

---

## Poll Loop

```
┌─────────────────────────────────────────────────────┐
│  Poll cycle (repeats every POLL_INTERVAL_SECONDS)   │
│                                                     │
│  1. Check rotation (inode) and truncation           │
│  2. Evict stale pending entries (TTL)               │
│  3. Open file, seek to saved offset                 │
│  4. Read new lines until EOF                        │
│     └─ parse each line                              │
│        └─ extract fields                            │
│           └─ update stateful join dicts             │
│              └─ if end event matched: queue metric  │
│  5. Save new offset to state file                   │
│  6. Flush queued metrics (async, batched)           │
│  7. Sleep POLL_INTERVAL_SECONDS                     │
└─────────────────────────────────────────────────────┘
```

---

## Configuration Constants

```python
LOG_FILE_PATH        = "/var/log/otel/process-logs.json"
OFFSET_STATE_FILE    = ".offset_state.json"
INSTANA_ENDPOINT     = "https://<instana-backend-endpoint>:4318"
INSTANA_API_KEY      = "<your-instana-agent-key>"
POLL_INTERVAL_SECONDS = 5       # how often to check the file for new lines
PENDING_TTL_SECONDS   = 300     # evict unmatched starts after this many seconds
METRIC_BATCH_SIZE     = 100     # max metrics per OTLP export call
```

---

## Upstream OTel Collector Recommendations

These settings on the upstream Collector directly affect script performance and reliability.

### Enable file rotation (required)

Without rotation the log file grows indefinitely. The script handles large files via offset
tracking, but unbounded growth will eventually exhaust disk space.

```yaml
exporters:
  file:
    path: /var/log/otel/process-logs.json
    rotation:
      max_megabytes: 100
      max_days: 3
      max_backups: 5
```

### Increase batch timeout (recommended)

A short batch timeout (e.g. 1s) generates many small writes per minute. Increasing it reduces
write frequency and I/O contention without meaningfully increasing metric latency.

```yaml
processors:
  batch:
    timeout: 10s
    send_batch_size: 512
```

### Trim unused attributes (optional)

The script uses only 5 attributes. Stripping the remaining ~25 attributes per record reduces
JSON payload size by approximately 60–70%, lowering both disk usage and parse time.

```yaml
processors:
  transform/trim_log_attrs:
    log_statements:
      - context: log
        statements:
          - keep_keys(attributes, ["processId", "stepName", "WF.NAME", "nodeType", "eventId"])
```

---

## Error Handling

| Scenario | Behaviour |
|----------|-----------|
| File not found on startup | Log error, retry on next poll cycle |
| Malformed JSON line | Log warning with line number, skip line, continue |
| Instana push failure | Log error, retain metrics in queue, retry on next flush |
| End event with no matching start | Log warning, discard |
| Crash mid-cycle | On restart: re-read from last saved offset (may reprocess last partial batch) |

---

## Future: Phase 2 — Embedded OTLP gRPC Receiver

The current file-poll approach introduces up to `POLL_INTERVAL_SECONDS` of latency and depends
on a shared filesystem between the upstream Collector and the script.

Phase 2 will replace the file reader with an embedded gRPC server implementing the OTLP
`LogsService`, allowing the upstream Collector to push log records directly to the script in
real time. The stateful join logic, TTL eviction, metric batching, and Instana export are
unchanged — only the data ingestion layer differs.

```
Phase 1:  Collector → file → [poll] → script → Instana
Phase 2:  Collector → gRPC push    → script → Instana
```

---

## Dependencies

```
opentelemetry-sdk>=1.20.0
opentelemetry-exporter-otlp-proto-http>=1.20.0
```

No other third-party dependencies. The file I/O, offset state, TTL eviction, and threading logic
use Python standard library only (`os`, `json`, `time`, `threading`, `concurrent.futures`).
