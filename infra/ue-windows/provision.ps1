# Provisions the Unreal workstation image (Windows Server 2022) on the build instance. Run as SYSTEM by
# infra/ue-windows/build-ami.sh through SSM; a reboot follows, then finalize.ps1.
# Installs: NVIDIA GRID driver (AWS-licensed for EC2 G instances), Amazon DCV (free on EC2), AWS CLI, Firefox,
# the boot/idle scheduled tasks and an auto-logon user. The Epic Games Launcher installer is only downloaded to the
# desktop: Brandon runs it and accepts Epic's license himself.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
function Log($m) { Write-Output "==> $m" }
$Dir = 'C:\humanoid-ue'
New-Item -ItemType Directory -Force $Dir, "$Dir\dl" | Out-Null

Log 'Scripts from S3'
foreach ($f in 'boot.ps1', 'idle.ps1', 'finalize.ps1') {
  Read-S3Object -BucketName $env:HUMANOID_BUCKET -Key "code/ue-windows/$f" -File "$Dir\$f" -Region us-east-1 | Out-Null
}

Log 'NVIDIA GRID driver (s3://ec2-windows-nvidia-drivers/latest)'
$obj = Get-S3Object -BucketName ec2-windows-nvidia-drivers -KeyPrefix latest -Region us-east-1 |
  Where-Object { $_.Key -like '*server2022*.exe' } | Sort-Object LastModified | Select-Object -Last 1
if (-not $obj) { throw 'no GRID driver for Server 2022 in ec2-windows-nvidia-drivers/latest' }
$drv = "$Dir\dl\nvidia-grid.exe"
Read-S3Object -BucketName ec2-windows-nvidia-drivers -Key $obj.Key -File $drv -Region us-east-1 | Out-Null
Log "  $($obj.Key)"
$p = Start-Process $drv -ArgumentList '-s', '-noreboot', '-clean' -Wait -PassThru
if ($p.ExitCode -notin 0, 1) { throw "NVIDIA installer exit code $($p.ExitCode)" }
# AWS docs: hide the license page; the GRID license on EC2 comes from AWS.
New-Item -Force 'HKLM:\SOFTWARE\NVIDIA Corporation\Global\GridLicensing' | Out-Null
Set-ItemProperty 'HKLM:\SOFTWARE\NVIDIA Corporation\Global\GridLicensing' NvCplDisableManageLicensePage 1 -Type DWord

Log 'AWS CLI v2'
Invoke-WebRequest https://awscli.amazonaws.com/AWSCLIV2.msi -OutFile "$Dir\dl\awscli.msi"
Start-Process msiexec.exe -ArgumentList '/i', "$Dir\dl\awscli.msi", '/quiet', '/norestart' -Wait

Log 'Firefox'
Invoke-WebRequest 'https://download.mozilla.org/?product=firefox-msi-latest-ssl&os=win64&lang=en-US' -OutFile "$Dir\dl\firefox.msi"
Start-Process msiexec.exe -ArgumentList '/i', "$Dir\dl\firefox.msi", '/quiet', '/norestart' -Wait

Log 'Auto-logon user "humanoid" (random password, never printed)'
# Same trust model as the Linux image's auto-login: the desktop is only reachable through the SSM tunnel.
Add-Type -AssemblyName System.Web
$pw = [System.Web.Security.Membership]::GeneratePassword(32, 6)
if (-not (Get-LocalUser humanoid -ErrorAction SilentlyContinue)) {
  New-LocalUser humanoid -Password (ConvertTo-SecureString $pw -AsPlainText -Force) -PasswordNeverExpires -AccountNeverExpires | Out-Null
} else {
  Set-LocalUser humanoid -Password (ConvertTo-SecureString $pw -AsPlainText -Force)
}
Add-LocalGroupMember Administrators humanoid -ErrorAction SilentlyContinue
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty $wl AutoAdminLogon '1'
Set-ItemProperty $wl DefaultUserName 'humanoid'
Set-ItemProperty $wl DefaultDomainName '.'
Set-ItemProperty $wl DefaultPassword $pw
Remove-Variable pw

Log 'Amazon DCV server (console session owned by humanoid, auth none: reachable only through SSM)'
Invoke-WebRequest https://d1uj6qtbmh3dt5.cloudfront.net/nice-dcv-server-x64-Release.msi -OutFile "$Dir\dl\dcv.msi"
$p = Start-Process msiexec.exe -ArgumentList '/i', "$Dir\dl\dcv.msi", 'ADDLOCAL=ALL', 'AUTOMATIC_SESSION_OWNER=humanoid', '/quiet', '/norestart', "/l*v `"$Dir\dcv-install.log`"" -Wait -PassThru
if ($p.ExitCode -notin 0, 3010) { throw "DCV installer exit code $($p.ExitCode)" }
$dcv = 'Registry::HKEY_USERS\S-1-5-18\Software\GSettings\com\nicesoftware\dcv'
foreach ($k in 'security', 'connectivity', 'session-management', 'session-management\automatic-console-session') {
  New-Item -Force "$dcv\$k" | Out-Null
}
Set-ItemProperty "$dcv\security" authentication 'none'
Set-ItemProperty "$dcv\connectivity" web-port 8443 -Type DWord
Set-ItemProperty "$dcv\session-management" create-session 1 -Type DWord
Set-ItemProperty "$dcv\session-management\automatic-console-session" owner 'humanoid'

Log 'Desktop settings: no lock screen, no sleep, no Server Manager, no automatic updates/reboots'
New-Item -Force 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization' | Out-Null
Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization' NoLockScreen 1 -Type DWord
New-Item -Force 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' | Out-Null
Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' NoAutoUpdate 1 -Type DWord
powercfg /change monitor-timeout-ac 0; powercfg /change standby-timeout-ac 0
Get-ScheduledTask -TaskName ServerManager -ErrorAction SilentlyContinue | Disable-ScheduledTask | Out-Null
# Defender scanning every Unreal file makes the editor and shader compiles much slower.
Add-MpPreference -ExclusionPath 'U:\' -ErrorAction SilentlyContinue

Log 'Epic Games Launcher installer on the desktop (Brandon installs it and accepts the license)'
try {
  Invoke-WebRequest 'https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi' `
    -OutFile 'C:\Users\Public\Desktop\EpicGamesLauncherInstaller.msi'
} catch { Write-Warning "Epic installer download failed ($_); download it in Firefox from https://store.epicgames.com/download" }

Log 'Scheduled tasks: boot (attach U:, forced shutdown) and idle shutdown every 5 min'
$ps = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$sys = New-ScheduledTaskPrincipal -UserId SYSTEM -RunLevel Highest -LogonType ServiceAccount
$set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)
Register-ScheduledTask humanoid-ue-boot -Force -Principal $sys -Settings $set -Trigger (New-ScheduledTaskTrigger -AtStartup) `
  -Action (New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File $Dir\boot.ps1") | Out-Null
$every5 = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5)
Register-ScheduledTask humanoid-ue-idle -Force -Principal $sys -Settings $set -Trigger $every5 `
  -Action (New-ScheduledTaskAction -Execute $ps -Argument "-NoProfile -ExecutionPolicy Bypass -File $Dir\idle.ps1") | Out-Null

Remove-Item -Recurse -Force "$Dir\dl"
Log 'PROVISION_OK'
