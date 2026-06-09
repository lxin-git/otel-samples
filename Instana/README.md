# Instana OpenTelemetry Integration Samples

This repository contains comprehensive sample guides for configuring and implementing Instana OpenTelemetry integrations to monitor various resources.

## Overview

The samples are organized into three main observability domains:

- **[Logs](./logs/)** - Log collection and processing examples
- **[Metrics](./metrics/)** - Metrics collection and monitoring examples  
- **[Traces](./traces/)** - Distributed tracing implementation examples

Each domain contains specific use cases demonstrating how to:
- Configure OpenTelemetry Collector components (receivers, processors, exporters)
- Build effective pipelines for data processing
- Integrate with Instana backend
- Monitor specific resource types

## Project Structure

```
.
├── logs/           # Log monitoring use cases
├── metrics/        # Metrics monitoring use cases
├── traces/         # Tracing use cases
└── AGENTS.md       # Agent configuration guidelines
```

## Getting Started

1. Navigate to the relevant domain directory (logs, metrics, or traces)
2. Choose a use case that matches your monitoring requirements
3. Follow the configuration examples and implementation guides
4. Adapt the samples to your specific environment

## Use Cases

Use cases will be progressively added to each domain. Each use case includes:
- Detailed configuration examples
- Receiver setup instructions
- Processor pipeline construction
- Integration with Instana
- Best practices and troubleshooting tips

## Prerequisites

- OpenTelemetry Collector installed
- Instana backend access
- Basic understanding of OpenTelemetry concepts

## Contributing

When adding new use cases, please follow the established structure and documentation patterns in each domain directory.

## Resources

- [OpenTelemetry Documentation](https://opentelemetry.io/docs/)
- [Instana Documentation](https://www.ibm.com/docs/en/instana-observability)
- [OpenTelemetry Collector Configuration](https://opentelemetry.io/docs/collector/configuration/)