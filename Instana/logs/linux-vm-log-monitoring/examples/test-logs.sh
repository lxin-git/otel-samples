#!/bin/bash
# Script to generate test logs for OpenTelemetry Collector testing
# Usage: ./test-logs.sh [log_file_path]

LOG_FILE="${1:-/var/log/application/app.log}"
TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

echo "Generating test logs to: $LOG_FILE"
echo "----------------------------------------"

# Create directory if it doesn't exist
mkdir -p "$(dirname "$LOG_FILE")"

# Generate various log levels
echo "$TIMESTAMP INFO Application started successfully" | tee -a "$LOG_FILE"
echo "$TIMESTAMP INFO Loading configuration" | tee -a "$LOG_FILE"
echo "$TIMESTAMP WARN Connection timeout detected" | tee -a "$LOG_FILE"
echo "$TIMESTAMP ERROR Database connection failed user=admin request_id=req-$(date +%s)-001" | tee -a "$LOG_FILE"
echo "$TIMESTAMP ERROR Failed to process request user=service request_id=req-$(date +%s)-002" | tee -a "$LOG_FILE"
echo "$TIMESTAMP CRITICAL Out of memory error user=system request_id=req-$(date +%s)-003" | tee -a "$LOG_FILE"
echo "$TIMESTAMP FATAL Application crashed user=system request_id=req-$(date +%s)-004" | tee -a "$LOG_FILE"
echo "$TIMESTAMP INFO Recovery completed" | tee -a "$LOG_FILE"

echo "----------------------------------------"
echo "Test logs generated successfully!"
echo "Expected filtered logs (ERROR/CRITICAL/FATAL): 4"
echo ""
echo "To verify collector is processing:"
echo "  sudo journalctl -u otelcol -f | grep -i 'error\|critical\|fatal'"

# Made with Bob
