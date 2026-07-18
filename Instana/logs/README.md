# Logs Monitoring Use Cases

This directory contains OpenTelemetry Collector configuration examples for collecting and processing logs to send to Instana.

## Overview

Log monitoring is essential for understanding application behavior, debugging issues, and maintaining system health. These use cases demonstrate how to configure the OpenTelemetry Collector to collect logs from various sources and send them to Instana.

## Common Receivers for Logs

- **Filelog Receiver** - Collect logs from files
- **OTLP Receiver** - Receive logs via OTLP protocol
- **Syslog Receiver** - Collect syslog messages
- **Journald Receiver** - Collect systemd journal logs
- **Windows Event Log Receiver** - Collect Windows event logs

## Use Cases

| Use Case | Description |
|----------|-------------|
| [Linux VM Log Monitoring](./linux-vm-log-monitoring/README.md) | Monitor log files on a Linux VM with regex filtering, send to Instana |
| [Kubernetes Pod Log Monitoring](./k8s-pod-log-monitoring/README.md) | Tail pod log files in a target namespace/pod via DaemonSet, filter with regex, visualize in Instana |

Use cases will be added progressively. Each use case will include:

- **Scenario Description** - What the use case addresses
- **Receiver Configuration** - How to collect the logs
- **Processor Pipeline** - How to process and enrich the logs
- **Exporter Configuration** - How to send logs to Instana
- **Complete Example** - Full working configuration
- **Testing & Validation** - How to verify the setup

## Use Case Template

When adding new use cases, create a subdirectory with the following structure:

```
use-case-name/
├── README.md              # Use case documentation
├── collector-config.yaml  # OpenTelemetry Collector configuration
└── examples/              # Sample log files or test data (optional)
```

## Getting Started

1. Choose a use case that matches your requirements
2. Review the configuration example
3. Adapt the configuration to your environment
4. Deploy and test the collector
5. Verify logs are appearing in Instana

## Best Practices

### Log Parsing

Use operators to parse structured logs:

```yaml
receivers:
  filelog:
    include: [/var/log/app/*.log]
    operators:
      - type: json_parser
        timestamp:
          parse_from: attributes.time
          layout: '%Y-%m-%d %H:%M:%S'
```

### Resource Attributes

Add resource attributes for better log correlation:

```yaml
processors:
  resource:
    attributes:
      - key: service.name
        value: "my-application"
        action: upsert
      - key: host.name
        value: "${HOST_NAME}"
        action: upsert
```

### Log Filtering

Filter out unnecessary logs to reduce volume:

```yaml
processors:
  filter:
    logs:
      exclude:
        match_type: regexp
        record_attributes:
          - key: message
            value: "^DEBUG.*"
```

## Troubleshooting

### Logs Not Appearing

1. Check collector logs for errors
2. Verify file paths and permissions
3. Confirm Instana endpoint connectivity
4. Test with logging exporter first

### Performance Issues

1. Adjust batch processor settings
2. Use include_file_path sparingly
3. Optimize regex patterns
4. Consider multiple collector instances

## References

- [Filelog Receiver Documentation](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/filelogreceiver)
- [Log Processing Operators](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/pkg/stanza/docs/operators)
- [Instana Log Monitoring](https://www.ibm.com/docs/en/instana-observability)