Pre-Implementation Discovery Checklist

1. Log Location & Access - Where are the audit logs located?
Are they written to stdout/stderr and visible via kubectl logs <pod_name>?
Or are they written to a file path inside the container (e.g., /app/logs/*.log) that requires kubectl exec to access?
If file-based, what is the exact directory path and file naming pattern? (e.g., /app/audit/logs/app-*.log)
Is the log directory mounted via a shared volume (emptyDir, PVC, hostPath)? If yes, what is the volume type and mount path?

2. Target Scope
What is the Kubernetes namespace where the target pods are running?
What is the pod name or label selector that identifies the pods to monitor? (e.g., app=payment-service)
Which container name inside the pod contains the logs to collect?
Do logs need to be collected from multiple pods / multiple namespaces simultaneously?


3. Log Format & Structure
What is the log format? Please provide a few representative sample lines, for example:

2024-06-01 12:00:00 ERROR Payment failed user_id=u123 request_id=req-456
{"timestamp":"2024-06-01T12:00:00Z","level":"ERROR","message":"Payment failed","userId":"u123"}

Are the logs plain text or structured JSON? Is there a consistent timestamp format in every log line?

4. Filtering Requirements
Which log entries are of interest and should be forwarded to Instana?
eg.
Specific log levels (e.g., ERROR and above only)?
Specific keywords or event types (e.g., DELETED, REMOVED...)?


6. Instana Environment
Is there an Instana Agent already running in the cluster?
If yes, what is the agent's service name / namespace in Kubernetes? (e.g., instana-agent.instana-agent)
If no, what is the Instana backend OTLP endpoint to connect directly? (format: https://<host>:4318)
What is the Instana Agent Key (or confirm who can provide it)?
7. Alerting & Dashboard Requirements
What alert conditions are required? (e.g., more than 10 errors in 5 minutes, any FATAL occurrence)
Who should be notified when an alert fires? (email / Slack / PagerDuty / webhook)
What information should be visible on the custom dashboard? (e.g., error count over time, top error sources, recent error log table)