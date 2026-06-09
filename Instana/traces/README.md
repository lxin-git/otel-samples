# Traces Monitoring Use Cases

This directory contains OpenTelemetry Collector configuration examples for collecting and processing distributed traces to send to Instana.

## Overview

Distributed tracing helps track requests as they flow through microservices and distributed systems. These use cases demonstrate how to configure the OpenTelemetry Collector to collect traces from various sources and send them to Instana.

## Common Receivers for Traces

- **OTLP Receiver** - Receive traces via OTLP protocol (recommended)
- **Jaeger Receiver** - Receive traces in Jaeger format
- **Zipkin Receiver** - Receive traces in Zipkin format
- **Kafka Receiver** - Receive traces from Kafka topics
- **AWS X-Ray Receiver** - Receive traces from AWS X-Ray

## Use Cases

Use cases will be added progressively. Each use case will include:

- **Scenario Description** - What the use case addresses
- **Receiver Configuration** - How to collect the traces
- **Processor Pipeline** - How to process and enrich the traces
- **Exporter Configuration** - How to send traces to Instana
- **Complete Example** - Full working configuration
- **Testing & Validation** - How to verify the setup

## Use Case Template

When adding new use cases, create a subdirectory with the following structure:

```
use-case-name/
├── README.md              # Use case documentation
├── collector-config.yaml  # OpenTelemetry Collector configuration
└── examples/              # Sample applications or test data (optional)
```

## Getting Started

1. Choose a use case that matches your requirements
2. Review the configuration example
3. Adapt the configuration to your environment
4. Deploy and test the collector
5. Verify traces are appearing in Instana

## Best Practices

### OTLP Receiver Configuration

Configure OTLP receiver for modern applications:

```yaml
receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
      http:
        endpoint: 0.0.0.0:4318
```

### Multi-Protocol Support

Support multiple trace formats for migration scenarios:

```yaml
receivers:
  otlp:
    protocols:
      grpc:
        endpoint: 0.0.0.0:4317
  jaeger:
    protocols:
      grpc:
        endpoint: 0.0.0.0:14250
      thrift_http:
        endpoint: 0.0.0.0:14268
  zipkin:
    endpoint: 0.0.0.0:9411
```

### Span Processing

Use processors to enrich and filter spans:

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
  
  attributes:
    actions:
      - key: http.user_agent
        action: delete
      - key: sensitive.data
        action: delete
```

### Sampling

Configure sampling to control trace volume:

```yaml
processors:
  probabilistic_sampler:
    sampling_percentage: 10
  
  tail_sampling:
    policies:
      - name: error-traces
        type: status_code
        status_code:
          status_codes: [ERROR]
      - name: slow-traces
        type: latency
        latency:
          threshold_ms: 1000
```

## Trace Context Propagation

Ensure proper context propagation across services:

- Use W3C Trace Context (recommended)
- Support B3 propagation for legacy systems
- Configure propagators in application SDKs

## Troubleshooting

### Traces Not Appearing

1. Check collector logs for receiver errors
2. Verify application instrumentation
3. Confirm trace context propagation
4. Test with logging exporter first

### Incomplete Traces

1. Check for missing spans
2. Verify all services are instrumented
3. Review sampling configuration
4. Check for network issues between services

### High Trace Volume

1. Implement appropriate sampling
2. Use tail-based sampling for important traces
3. Filter out health check spans
4. Adjust batch processor settings

### Performance Issues

1. Scale collector horizontally
2. Use load balancing for receivers
3. Optimize processor pipeline
4. Consider gateway deployment mode

## Span Attributes

### Standard Attributes

Follow OpenTelemetry semantic conventions:

- `service.name` - Service identifier
- `http.method` - HTTP method
- `http.status_code` - HTTP status code
- `db.system` - Database system
- `messaging.system` - Messaging system

### Custom Attributes

Add custom attributes for business context:

```yaml
processors:
  attributes:
    actions:
      - key: business.transaction.id
        from_attribute: transaction_id
        action: insert
```

## References

- [OTLP Receiver Documentation](https://github.com/open-telemetry/opentelemetry-collector/tree/main/receiver/otlpreceiver)
- [Jaeger Receiver Documentation](https://github.com/open-telemetry/opentelemetry-collector-contrib/tree/main/receiver/jaegerreceiver)
- [Trace Semantic Conventions](https://opentelemetry.io/docs/specs/semconv/general/trace/)
- [Instana Tracing](https://www.ibm.com/docs/en/instana-observability)