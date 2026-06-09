# Metrics Monitoring Use Cases

This directory contains OpenTelemetry Collector configuration examples for collecting and processing metrics to send to Instana.

## Overview

Metrics provide quantitative measurements of system and application performance. These use cases demonstrate how to configure the OpenTelemetry Collector to collect metrics from various sources and send them to Instana.

## Common Receivers for Metrics

- **Prometheus Receiver** - Scrape Prometheus-compatible endpoints
- **Host Metrics Receiver** - Collect system-level metrics (CPU, memory, disk, network)
- **OTLP Receiver** - Receive metrics via OTLP protocol
- **Kubernetes Cluster Receiver** - Collect Kubernetes cluster metrics
- **Docker Stats Receiver** - Collect Docker container metrics
- **JMX Receiver** - Collect JMX metrics from Java applications

## Use Cases

Use cases will be added progressively. Each use case will include:

- **Scenario Description** - What the use case addresses
- **Receiver Configuration** - How to collect the metrics
- **Processor Pipeline** - How to process and transform the metrics
- **Exporter Configuration** - How to send metrics to Instana
- **Complete Example** - Full working configuration
- **Testing & Validation** - How to verify the setup

## Use Case Template

When adding new use cases, create a subdirectory with the following structure:

```
use-case-name/
├── README.md              # Use case documentation
├── collector-config.yaml  # OpenTelemetry Collector configuration
└── examples/              # Sample configurations or test data (optional)
```

## Getting Started

1. Choose a use case that matches your requirements
2. Review the configuration example
3. Adapt the configuration to your environment
4. Deploy and test the collector
5. Verify metrics are appearing in Instana

## Best Practices

### Host Metrics Collection

Collect comprehensive system metrics:

```yaml
receivers:
  hostmetrics:
    collection_interval: 30s
    scrapers:
      cpu:
      memory:
      disk:
      filesystem:
      network:
      load:
      process:
```

### Prometheus Scraping

Configure Prometheus receiver for application metrics:

```yaml
receivers:
  prometheus:
    config:
      scrape_configs:
        - job_name: 'my-app'
          scrape_interval: 30s
          static_configs:
            - targets: ['localhost:8080']
```

### Metric Transformation

Use processors to transform metrics:

```yaml
processors:
  metricstransform:
    transforms:
      - include: ^system\.cpu\..*
        match_type: regexp
        action: update
        new_name: host.cpu.$1
```

### Resource Attributes

Add resource attributes for better metric correlation:

```yaml
processors:
  resource:
    attributes:
      - key: service.name
        value: "my-service"
        action: upsert
      - key: deployment.environment
        value: "production"
        action: upsert
```

## Metric Types

### Counter
Cumulative metric that only increases (e.g., request count, error count)

### Gauge
Point-in-time measurement (e.g., CPU usage, memory usage)

### Histogram
Distribution of values (e.g., request duration, response size)

### Summary
Similar to histogram but with quantiles calculated client-side

## Troubleshooting

### Metrics Not Appearing

1. Check collector logs for scrape errors
2. Verify endpoint accessibility
3. Confirm metric format compatibility
4. Test with logging exporter first

### High Cardinality Issues

1. Filter unnecessary labels
2. Aggregate metrics where appropriate
3. Use metric relabeling
4. Adjust collection intervals

### Performance Optimization

1. Adjust scrape intervals based on needs
2. Use batch processor effectively
3. Enable delta temporality when supported
4. Consider collector scaling

## References

- [Host Metrics Receiver Documentation](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/hostmetricsreceiver)
- [Prometheus Receiver Documentation](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/prometheusreceiver)
- [Metrics Data Model](https://opentelemetry.io/docs/specs/otel/metrics/data-model/)
- [Instana Metrics Monitoring](https://www.ibm.com/docs/en/instana-observability)