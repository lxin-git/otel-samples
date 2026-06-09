# Linux VM Log Monitoring with Regex Filtering

## Overview

This use case demonstrates how to monitor log files on a Linux VM using the OpenTelemetry Collector, filter specific log entries using regex patterns, and send them to Instana for visualization and alerting. The configuration captures ERROR, CRITICAL, and FATAL level logs, extracts relevant fields, and enables creation of custom dashboards and smart alerts in Instana.

**Key Features:**
- Monitor multiple log files on Linux VM
- Filter logs using regex patterns (ERROR, CRITICAL, FATAL)
- Extract structured data from log messages
- Send filtered logs to Instana Agent
- Enable custom dashboard creation in Instana UI
- Support for smart alert configuration

## Prerequisites

### Software Requirements
- OpenTelemetry Collector Contrib (v0.90.0 or later)
- Linux VM with systemd (Ubuntu 20.04+, RHEL 8+, or similar)
- Instana Agent or Backend access
- Read permissions for target log files

### Access Requirements
- Instana Agent Key
- Instana Backend Endpoint
- Root or sudo access for collector installation
- Network connectivity to Instana backend (port 4317)

### Log File Requirements
- Log files must be readable by the collector user
- Logs should follow a consistent format for regex parsing
- Recommended format: `YYYY-MM-DD HH:MM:SS LEVEL MESSAGE`

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                         Linux VM                                 │
│                                                                   │
│  ┌──────────────┐      ┌──────────────────────────────────┐    │
│  │  Log Files   │      │  OpenTelemetry Collector         │    │
│  │              │      │                                   │    │
│  │ /var/log/    │─────▶│  1. Filelog Receiver             │    │
│  │ application/ │      │     - Read log files              │    │
│  │ *.log        │      │     - Parse with regex            │    │
│  │              │      │                                   │    │
│  │ /var/log/    │      │  2. Filter Operator               │    │
│  │ myapp/       │      │     - Match ERROR/CRITICAL/FATAL  │    │
│  │ *.log        │      │     - Extract fields              │    │
│  └──────────────┘      │                                   │    │
│                        │  3. Processors                    │    │
│                        │     - Memory Limiter              │    │
│                        │     - Batch                       │    │
│                        │     - Resource Attributes         │    │
│                        │     - Attributes Cleanup          │    │
│                        │                                   │    │
│                        │  4. OTLP Exporter                 │    │
│                        │     - Send to Instana             │    │
│                        └──────────────┬────────────────────┘    │
└───────────────────────────────────────┼──────────────────────────┘
                                        │
                                        │ OTLP/gRPC
                                        │ Port 4317
                                        ▼
                        ┌───────────────────────────┐
                        │   Instana Backend         │
                        │                           │
                        │  - Log Storage            │
                        │  - Custom Dashboards      │
                        │  - Smart Alerts           │
                        │  - Log Analytics          │
                        └───────────────────────────┘
```

## Configuration Details

### Receiver Setup

The filelog receiver monitors specified log files and applies regex parsing:

```yaml
receivers:
  filelog:
    include:
      - /var/log/application/*.log
      - /var/log/myapp/*.log
    exclude:
      - /var/log/application/*.gz
      - /var/log/myapp/*.old
    
    start_at: beginning
    include_file_path: true
    include_file_name: true
    
    operators:
      # Parse log format: YYYY-MM-DD HH:MM:SS LEVEL MESSAGE
      - type: regex_parser
        regex: '^(?P<timestamp>\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s+(?P<level>\w+)\s+(?P<message>.*)$'
        timestamp:
          parse_from: attributes.timestamp
          layout: '%Y-%m-%d %H:%M:%S'
      
      # Filter: Only capture ERROR, CRITICAL, FATAL logs
      - type: filter
        expr: 'attributes.level matches "^(ERROR|CRITICAL|FATAL)$"'
      
      # Extract user field if present
      - type: regex_parser
        regex: 'user=(?P<user>\w+)'
        parse_to: attributes
        if: 'body matches "user="'
      
      # Extract request_id if present
      - type: regex_parser
        regex: 'request_id=(?P<request_id>[\w-]+)'
        parse_to: attributes
        if: 'body matches "request_id="'
```

**Key Points:**
- `include`: Specify log file paths to monitor
- `exclude`: Skip archived or rotated logs
- `start_at: beginning`: Read from start for new files
- Regex parser extracts timestamp, level, and message
- Filter operator captures only ERROR/CRITICAL/FATAL logs
- Additional regex parsers extract structured fields

### Processor Pipeline

```yaml
processors:
  memory_limiter:
    check_interval: 1s
    limit_mib: 512
    spike_limit_mib: 128
  
  batch:
    timeout: 10s
    send_batch_size: 1024
  
  resource:
    attributes:
      - key: service.name
        value: "linux-vm-logs"
        action: upsert
      - key: host.name
        value: "${HOST_NAME}"
        action: upsert
      - key: deployment.environment
        value: "${ENVIRONMENT:-production}"
        action: upsert
  
  attributes:
    actions:
      - key: password
        action: delete
      - key: token
        action: delete
```

**Processing Steps:**
1. **Memory Limiter**: Prevents OOM by limiting memory usage
2. **Batch**: Groups logs for efficient transmission
3. **Resource**: Adds service identification attributes
4. **Attributes**: Removes sensitive data, adds metadata

### Exporter Configuration

```yaml
exporters:
  otlp:
    endpoint: "<instana-backend-endpoint>:4317"
    headers:
      x-instana-key: "<your-instana-agent-key>"
    tls:
      insecure: false
    retry_on_failure:
      enabled: true
      initial_interval: 5s
      max_interval: 30s
    sending_queue:
      enabled: true
      num_consumers: 10
      queue_size: 5000
```

**Important:**
- Replace `<instana-backend-endpoint>` with your Instana backend URL
- Replace `<your-instana-agent-key>` with your actual agent key
- Port 4317 is required for OTLP/gRPC
- TLS is enabled by default for secure transmission

## Deployment

### Step 1: Install OpenTelemetry Collector

```bash
# Download and install collector
wget https://github.com/open-telemetry/opentelemetry-collector-releases/releases/download/v0.90.0/otelcol-contrib_0.90.0_linux_amd64.tar.gz
tar -xzf otelcol-contrib_0.90.0_linux_amd64.tar.gz
sudo mv otelcol-contrib /usr/local/bin/

# Create directories
sudo mkdir -p /etc/otelcol
sudo mkdir -p /var/lib/otelcol/file_storage
sudo mkdir -p /var/log/otelcol
```

### Step 2: Configure Collector

```bash
# Copy configuration file
sudo cp collector-config.yaml /etc/otelcol/config.yaml

# Update configuration with your values
sudo vi /etc/otelcol/config.yaml
# Replace <instana-backend-endpoint> and <your-instana-agent-key>
```

### Step 3: Set Environment Variables

```bash
# Create environment file
sudo tee /etc/otelcol/environment << EOF
HOST_NAME=$(hostname)
ENVIRONMENT=production
EOF
```

### Step 4: Create Systemd Service

```bash
# Create service file
sudo tee /etc/systemd/system/otelcol.service << EOF
[Unit]
Description=OpenTelemetry Collector
After=network.target

[Service]
Type=simple
User=root
EnvironmentFile=/etc/otelcol/environment
ExecStart=/usr/local/bin/otelcol-contrib --config=/etc/otelcol/config.yaml
Restart=on-failure
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd and start service
sudo systemctl daemon-reload
sudo systemctl enable otelcol
sudo systemctl start otelcol
```

### Step 5: Verify Deployment

```bash
# Check service status
sudo systemctl status otelcol

# View collector logs
sudo journalctl -u otelcol -f

# Check health endpoint
curl http://localhost:13133
```

## Testing

### Generate Test Logs

Create test log entries to verify the setup:

```bash
# Create test log directory
sudo mkdir -p /var/log/application

# Generate ERROR logs
echo "$(date '+%Y-%m-%d %H:%M:%S') ERROR Database connection failed user=admin request_id=req-123" | sudo tee -a /var/log/application/app.log

echo "$(date '+%Y-%m-%d %H:%M:%S') CRITICAL Out of memory error user=system request_id=req-456" | sudo tee -a /var/log/application/app.log

echo "$(date '+%Y-%m-%d %H:%M:%S') FATAL Application crashed user=service request_id=req-789" | sudo tee -a /var/log/application/app.log

# Generate INFO logs (should be filtered out)
echo "$(date '+%Y-%m-%d %H:%M:%S') INFO Application started successfully" | sudo tee -a /var/log/application/app.log
```

### Verify in Collector Logs

```bash
# Check if logs are being processed
sudo journalctl -u otelcol -f | grep -i "error\|critical\|fatal"
```

### Verify in Instana UI

1. **Navigate to Logs View:**
   - Open Instana UI
   - Go to Analytics → Logs
   - Filter by `service.name: linux-vm-logs`

2. **Verify Log Attributes:**
   - Check for `level` attribute (ERROR, CRITICAL, FATAL)
   - Verify `user` and `request_id` fields are extracted
   - Confirm `host.name` and `deployment.environment` are present

3. **Create Custom Dashboard:**
   - Go to Dashboards → Create New Dashboard
   - Add widget: "Log Count by Level"
     - Query: `service.name:linux-vm-logs`
     - Group by: `level`
   - Add widget: "Error Logs Timeline"
     - Query: `service.name:linux-vm-logs AND level:ERROR`
     - Visualization: Time series
   - Add widget: "Top Users with Errors"
     - Query: `service.name:linux-vm-logs AND level:(ERROR OR CRITICAL)`
     - Group by: `user`
     - Visualization: Top list

4. **Create Smart Alert:**
   - Go to Settings → Alerts → New Alert
   - Name: "High Error Rate on Linux VM"
   - Condition:
     - Metric: Log count
     - Query: `service.name:linux-vm-logs AND level:(ERROR OR CRITICAL OR FATAL)`
     - Threshold: Count > 10 in 5 minutes
   - Notification: Configure email/Slack/webhook
   - Save alert

## Troubleshooting

### Logs Not Appearing in Instana

**Check collector is running:**
```bash
sudo systemctl status otelcol
```

**Verify log file permissions:**
```bash
ls -la /var/log/application/
# Collector must have read access
```

**Check collector logs for errors:**
```bash
sudo journalctl -u otelcol -n 100 --no-pager
```

**Test connectivity to Instana:**
```bash
# Replace with your endpoint
telnet <instana-backend-endpoint> 4317
```

### Regex Not Matching Logs

**Enable debug logging:**
```yaml
service:
  telemetry:
    logs:
      level: debug
```

**Test regex pattern:**
```bash
# Use example logs to test regex
cat examples/sample-app.log
```

**Common issues:**
- Timestamp format mismatch
- Extra whitespace in log format
- Different log level naming (e.g., "ERR" vs "ERROR")

### High Memory Usage

**Adjust memory limiter:**
```yaml
processors:
  memory_limiter:
    limit_mib: 256  # Reduce limit
    spike_limit_mib: 64
```

**Reduce batch size:**
```yaml
processors:
  batch:
    send_batch_size: 512  # Reduce from 1024
```

### Missing Extracted Fields

**Verify regex patterns match log format:**
```bash
# Check actual log format
tail -f /var/log/application/app.log
```

**Update regex patterns in config:**
```yaml
operators:
  - type: regex_parser
    regex: 'your-pattern-here'
    parse_to: attributes
```

## References

- [OpenTelemetry Filelog Receiver](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/filelogreceiver)
- [Log Processing Operators](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/pkg/stanza/docs/operators)
- [Regex Parser Operator](https://github.com/open-telemetry/opentelemetry-collector-contrib/blob/main/pkg/stanza/docs/operators/regex_parser.md)
- [Filter Operator](https://github.com/open-telemetry/opentelemetry-collector-contrib/blob/main/pkg/stanza/docs/operators/filter.md)
- [Instana Log Monitoring](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-monitoring-logs)
- [Instana Custom Dashboards](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-custom-dashboards)
- [Instana Smart Alerts](https://www.ibm.com/docs/en/instana-observability/current?topic=instana-smart-alerts)