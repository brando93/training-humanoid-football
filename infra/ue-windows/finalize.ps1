# Runs on the build instance after the post-provision reboot: waits for the auto-logon, points the user's
# Downloads folder to the data volume (U:\downloads) and checks GPU + DCV. Prints FINALIZE_OK when the image is good.
$ErrorActionPreference = 'Stop'
function Log($m) { Write-Output "==> $m" }

Log 'Waiting for the auto-logon of "humanoid"'
$sid = (Get-LocalUser humanoid).SID.Value
for ($i = 0; $i -lt 60 -and -not (Test-Path "Registry::HKEY_USERS\$sid"); $i++) { Start-Sleep 5 }
if (-not (Test-Path "Registry::HKEY_USERS\$sid")) { throw 'auto-logon did not happen (no user hive loaded)' }

Log 'Downloads -> U:\downloads (the data volume; the root disk is small)'
$usf = "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders"
Set-ItemProperty $usf '{374DE290-123F-4565-9164-39C4925E467B}' 'U:\downloads' -Type ExpandString

Log 'GPU'
$smi = Get-ChildItem 'C:\Windows\System32\DriverStore\FileRepository' -Recurse -Filter nvidia-smi.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $smi) { $smi = Get-Item 'C:\Windows\System32\nvidia-smi.exe' -ErrorAction SilentlyContinue }
if (-not $smi) { throw 'nvidia-smi not found: driver not installed' }
& $smi.FullName -L
if ($LASTEXITCODE -ne 0) { throw 'nvidia-smi failed' }

Log 'DCV'
$svc = Get-Service dcvserver
if ($svc.Status -ne 'Running') { throw "dcvserver is $($svc.Status)" }
& 'C:\Program Files\NICE\DCV\Server\bin\dcv.exe' list-sessions
if (-not (Get-NetTCPConnection -LocalPort 8443 -State Listen -ErrorAction SilentlyContinue)) { throw 'DCV is not listening on 8443' }

Log 'FINALIZE_OK'
