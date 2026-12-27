# Every 5 min (scheduled task humanoid-ue-idle): if no DCV viewer is connected (the SSM tunnel shows up as an
# established local TCP connection on 8443) and no job holds C:\ProgramData\humanoid-ue\busy, for longer than the
# IdleMin tag, shut down (= terminate).
$ErrorActionPreference = 'Stop'
if (((Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime).TotalMinutes -lt 10) { exit 0 }
$tok = Invoke-RestMethod -Method Put http://169.254.169.254/latest/api/token -Headers @{ 'X-aws-ec2-metadata-token-ttl-seconds' = '60' }
function Tag($k, $d) {
  try { Invoke-RestMethod "http://169.254.169.254/latest/meta-data/tags/instance/$k" -Headers @{ 'X-aws-ec2-metadata-token' = $tok } } catch { $d }
}
if ((Tag Purpose '') -eq 'ami-build') { exit 0 }
$idle = [int](Tag IdleMin 30)
$d = 'C:\ProgramData\humanoid-ue'
New-Item -ItemType Directory -Force $d | Out-Null
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
if (-not (Test-Path "$d\last_active")) { Set-Content "$d\last_active" $now }
$viewer = Get-NetTCPConnection -LocalPort 8443 -State Established -ErrorAction SilentlyContinue
if ($viewer -or (Test-Path "$d\busy")) {
  Set-Content "$d\last_active" $now
} elseif ($now - [long](Get-Content "$d\last_active") -gt $idle * 60) {
  shutdown.exe /s /t 0 /c "humanoid-ue: idle for more than $idle min"
}
