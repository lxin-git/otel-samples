## Env
selk1.fyre.ibm.com

## Install otel collector

### Send directly to Instana backend

```sh
cd /root/otel
curl -Lo instana_otelcol_setup.sh https://github.com/instana/instana-otel-collector/releases/latest/download/instana-otel-collector-installer-latest-linux-amd64.sh
chmod +x instana_otelcol_setup.sh

export INSTALL_PATH=<install_path>
export INSTANA_KEY=<instana_key>
export INSTANA_OTEL_ENDPOINT_GRPC=<grpc_endpoint>
export INSTANA_OTEL_ENDPOINT_HTTP=<http_endpoint>

export USE_SUPERVISOR_SERVICE=true
export INSTANA_OPAMP_ENDPOINT=<opamp_endpoint>
# When you enable the supervisor service (-u true), you must provide -o by setting INSTANA_OPAMP_ENDPOINT in the command line.
# OpAMP endpoints
#   SaaS: wss://opamp-<region>-saas.instana.io:443/v1/opamp
#   Self-hosted: wss://opamp-acceptor.<your-instana-base-domain>:443/v1/opamp


./instana_otelcol_setup.sh -a <INSTANA_KEY> -e <INSTANA_OTEL_ENDPOINT_GRPC> -H <INSTANA_OTEL_ENDPOINT_HTTP> -u <USE_SUPERVISOR_SERVICE> -o <opamp_endpoint> <install_path>
```

sample output:
```console
[root@selk1 otel]# export INSTALL_PATH=/opt/instana/IDOT
export INSTANA_KEY=IYUKKimCQ-6qVTawqCHPEw
export INSTANA_OTEL_ENDPOINT_GRPC=otlp-grpc-red-saas.instana.io:443
export INSTANA_OTEL_ENDPOINT_HTTP=otlp-http-red-saas.instana.io:443
export USE_SUPERVISOR_SERVICE=true
export INSTANA_OPAMP_ENDPOINT=wss://opamp-red-saas.instana.io:443/v1/opamp
[root@selk1 otel]# mkdir -p ${INSTALL_PATH}

[root@selk1 otel]# ./instana_otelcol_setup.sh -a ${INSTANA_KEY} -e ${INSTANA_OTEL_ENDPOINT_GRPC} -H ${INSTANA_OTEL_ENDPOINT_HTTP} -u ${USE_SUPERVISOR_SERVICE} -o ${INSTANA_OPAMP_ENDPOINT} ${INSTALL_PATH}
Extracting package to /opt/instana/IDOT...
Creating config.env file...
Creating config.yaml from config.example.yaml...
Running instana_supervisor_service.sh install...
[Unit]
Description=Instana Collector Service (Supervisor)
After=network.target

[Service]
ExecStart=/opt/instana/IDOT/collector/bin/supervisor
EnvironmentFile=/opt/instana/IDOT/collector/config/config.env
Restart=always
User=root
WorkingDirectory=/opt/instana/IDOT/collector/bin

[Install]
WantedBy=multi-user.target
Created symlink /etc/systemd/system/multi-user.target.wants/instana-collector.service → /etc/systemd/system/instana-collector.service.
● instana-collector.service - Instana Collector Service (Supervisor)
     Loaded: loaded (/etc/systemd/system/instana-collector.service; enabled; preset: disabled)
     Active: active (running) since Tue 2026-06-09 03:29:02 PDT; 64ms ago
   Main PID: 110008 (supervisor)
      Tasks: 6 (limit: 100406)
     Memory: 7.4M (peak: 7.6M)
        CPU: 55ms
     CGroup: /system.slice/instana-collector.service
             ├─110008 /opt/instana/IDOT/collector/bin/supervisor
             └─110026

Jun 09 03:29:02 selk1.fyre.ibm.com systemd[1]: Started Instana Collector Service (Supervisor).
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.423-0700        INFO        Loaded supervisor configuration        {"path": "../config/supervisor.yaml"}
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.424-0700        INFO        Using OpAMP provider
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.425-0700        INFO        Supervisor configuration loaded with environment variable expansion        {"configPath": "…pervisor.yaml"}
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.430-0700        INFO        Loaded effective config from file        {"path": "../config/config.yaml"}
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.430-0700        INFO        Agent state initialized with instance ID:
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.434-0700        INFO        OpAMP communication provider initialized        {"serverURL": "wss://opamp-orange-saas.inst…tel-collector"}
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.435-0700        INFO        Supervisor created successfully
Jun 09 03:29:02 selk1.fyre.ibm.com supervisor[110008]: 2026-06-09T03:29:02.442-0700        INFO        Agent process started        {"PID: ": 110027}
Hint: Some lines were ellipsized, use -l to show in full.
Installation complete. Files are available at /opt/instana/IDOT.
```

