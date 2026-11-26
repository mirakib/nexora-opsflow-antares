# D4-04 (#657513, #657514, #657515) - Scrape DEV and PROD. Every target carries team and env labels (Handbook 9.2).
# __DEV_HOST__ / __PROD_HOST__ are filled by provision-monitoring.sh from monitoring/.env.
global:
  scrape_interval: 30s
  scrape_timeout: 10s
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
