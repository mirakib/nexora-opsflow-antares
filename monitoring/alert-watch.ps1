# D5-01.3 (#658153) - Alert test recorder. Run on the monitoring workstation (Windows PowerShell):
#   powershell -ExecutionPolicy Bypass -File monitoring\alert-watch.ps1 -Log .evidence\d5-01-alert-watch.txt
# Every 5 s it writes one line: time, probe result per environment, OpsFlowDown state per environment.
# A line "CHANGE ..." is written whenever an alert appears, changes state or disappears: those are the
# pending / firing / resolved timestamps for the alert test record. Stop with Ctrl+C.
param(
  [string]$Prometheus = "http://192.168.56.60:9090",
  [string]$Alertmanager = "http://192.168.56.60:9093",
  [string]$Log = ".evidence\d5-01-alert-watch.txt",
  [int]$IntervalSeconds = 5
)
$ErrorActionPreference = "Stop"
$last = @{}
function Write-Line([string]$text) { $text | Tee-Object -FilePath $Log -Append }
Write-Line ("START {0} prometheus={1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Prometheus)
while ($true) {
  $t = Get-Date -Format "HH:mm:ss"
  try {
    $probe = (Invoke-RestMethod -TimeoutSec 5 "$Prometheus/api/v1/query?query=probe_success").data.result |
      ForEach-Object { "{0}={1}" -f $_.metric.env, $_.value[1] }
    $alerts = (Invoke-RestMethod -TimeoutSec 5 "$Prometheus/api/v1/alerts").data.alerts |
      Where-Object { $_.labels.alertname -eq "OpsFlowDown" }
    $now = @{}
    foreach ($a in $alerts) { $now[$a.labels.env] = "$($a.state) (active since $($a.activeAt))" }
    foreach ($e in (@($last.Keys) + @($now.Keys) | Select-Object -Unique)) {
      $before = $last[$e]; $after = $now[$e]
      if ($before -ne $after) {
        if (-not $after) { $after = "RESOLVED (no longer active)" }
        if (-not $before) { $before = "none" }
        Write-Line ("CHANGE {0} env={1}: {2} -> {3}" -f $t, $e, $before, $after)
      }
    }
    $last = $now
    $am = @((Invoke-RestMethod -TimeoutSec 5 "$Alertmanager/api/v2/alerts") |
      Where-Object { $_.labels.alertname -eq "OpsFlowDown" } |
      ForEach-Object { "{0}:{1} since {2}" -f $_.labels.env, $_.status.state, $_.startsAt })
    $state = if ($now.Count) { ($now.GetEnumerator() | ForEach-Object { "$($_.Key):$($_.Value)" }) -join "; " } else { "none" }
    $amText = if ($am.Count) { $am -join "; " } else { "none" }
    Write-Line ("{0} probe[{1}] prometheus[{2}] alertmanager[{3}]" -f $t, ($probe -join " "), $state, $amText)
  } catch {
    Write-Line ("{0} ERROR {1}" -f $t, $_.Exception.Message)
  }
  Start-Sleep -Seconds $IntervalSeconds
}
