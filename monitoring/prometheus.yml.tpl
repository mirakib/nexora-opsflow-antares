# D4-04 (#657513, #657514, #657515) - Scrape DEV and PROD. Every target carries team and env labels (Handbook 9.2).
# D5-01 (#657653, #657654) - Availability probe through the blackbox exporter, alert rules, Alertmanager.
# __DEV_HOST__ / __PROD_HOST__ are filled by provision-monitoring.sh from monitoring/.env.
global:
  scrape_interval: 30s
  scrape_timeout: 10s
  evaluation_interval: 15s
rule_files:
  - /etc/prometheus/alerts.yml
alerting:
  alertmanagers:
    - static_configs:
        - targets: ["alertmanager:9093"]
scrape_configs:
  - job_name: opsflow-backend            # OpsFlow API metrics (HTTP requests, orders, process)
    metrics_path: /metrics
    static_configs:
      - targets: ["__DEV_HOST__:30091"]
        labels: { team: antares, env: dev }
      - targets: ["__PROD_HOST__:30091"]
        labels: { team: antares, env: prod }
  - job_name: kube-state-metrics         # Kubernetes workload health (pods ready, restarts, replicas)
    metrics_path: /metrics
    static_configs:
      - targets: ["__DEV_HOST__:30092"]
        labels: { team: antares, env: dev }
      - targets: ["__PROD_HOST__:30092"]
        labels: { team: antares, env: prod }
  - job_name: node-exporter              # Host CPU, RAM, disk, and network metrics
    metrics_path: /metrics
    static_configs:
      - targets: ["__DEV_HOST__:30093"]
        labels: { team: antares, env: dev }
      - targets: ["__PROD_HOST__:30093"]
        labels: { team: antares, env: prod }
  # Availability = the health endpoint answers 200 (backend + database). PROD is probed at the public entry
  # point (frontend nginx -> backend -> MySQL). DEV's entry point is host-only on Sujoy's PC, so DEV is probed
  # on the backend NodePort that is already forwarded to this workstation (DR-4).
  - job_name: opsflow-availability
    metrics_path: /probe
    params: { module: [http_2xx] }
    scrape_interval: 15s
    static_configs:
      - targets: ["http://__PROD_HOST__:30080/health/ready"]
        labels: { team: antares, env: prod }
      - targets: ["http://__DEV_HOST__:30091/health/ready"]
        labels: { team: antares, env: dev }
    relabel_configs:
      - source_labels: [__address__]
        target_label: __param_target
      - source_labels: [__param_target]
        target_label: instance
      - target_label: __address__
        replacement: blackbox:9115