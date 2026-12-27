# Runs at every boot as SYSTEM (scheduled task humanoid-ue-boot): schedules the forced shutdown and attaches the
# persistent data volume as U:. Log: C:\humanoid-ue\boot.log
$ErrorActionPreference = 'Stop'
Start-Transcript -Append C:\humanoid-ue\boot.log | Out-Null
$tok = Invoke-RestMethod -Method Put http://169.254.169.254/latest/api/token -Headers @{ 'X-aws-ec2-metadata-token-ttl-seconds' = '300' }
# Not "Md": in PowerShell an alias wins over a function, and md = mkdir.
function Get-Meta($p) { Invoke-RestMethod "http://169.254.169.254/latest/meta-data/$p" -Headers @{ 'X-aws-ec2-metadata-token' = $tok } }
function Tag($k, $d) { try { Get-Meta "tags/instance/$k" } catch { $d } }

# The image build instance must not attach (or format) the data volume: it would end up inside the AMI.
if ((Tag Purpose '') -eq 'ami-build') { 'ami-build instance: skipping'; exit 0 }
$iid = Get-Meta instance-id
$region = Get-Meta placement/region

# 1. Cost safeguard first: shutdown = terminate (launch template).
$max = [int](Tag MaxRunMin 240)
shutdown.exe /s /t ($max * 60) /c 'humanoid-ue: maximum session time reached'
New-Item -ItemType Directory -Force C:\ProgramData\humanoid-ue | Out-Null
Set-Content C:\ProgramData\humanoid-ue\last_active ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())

# 2. Persistent data volume as U:.
$aws = 'C:\Program Files\Amazon\AWSCLIV2\aws.exe'
$vol = & $aws ssm get-parameter --region $region --name /humanoid/ue/volume_id --query Parameter.Value --output text
for ($i = 0; $i -lt 60; $i++) {  # the previous session's volume may still be detaching
  if ((& $aws ec2 describe-volumes --region $region --volume-ids $vol --query 'Volumes[0].State' --output text) -eq 'available') { break }
  Start-Sleep 5
}
& $aws ec2 attach-volume --region $region --volume-id $vol --instance-id $iid --device xvdf | Out-Null
$serial = $vol -replace '-', ''
for ($i = 0; $i -lt 60; $i++) {
  $disk = Get-Disk | Where-Object { $_.SerialNumber -like "$serial*" }
  if ($disk) { break }
  Start-Sleep 2
}
if (-not $disk) { throw "data volume $vol did not appear" }
if ($disk.IsOffline) { Set-Disk -Number $disk.Number -IsOffline $false }
if ($disk.IsReadOnly) { Set-Disk -Number $disk.Number -IsReadOnly $false }
$disk = Get-Disk -Number $disk.Number
# Format ONLY a brand-new volume (no partition table). Note: a disk formatted on Linux without a partition table
# also reports RAW, so never point /humanoid/ue/volume_id at a Linux volume.
if ($disk.PartitionStyle -eq 'RAW') {
  'new volume: creating NTFS U:'
  Initialize-Disk -Number $disk.Number -PartitionStyle GPT
  New-Partition -DiskNumber $disk.Number -UseMaximumSize -DriveLetter U |
    Format-Volume -FileSystem NTFS -NewFileSystemLabel UE -Confirm:$false | Out-Null
} else {
  $part = Get-Partition -DiskNumber $disk.Number | Where-Object Type -eq 'Basic' | Sort-Object Size | Select-Object -Last 1
  if ($part.DriveLetter -ne 'U') { Set-Partition -InputObject $part -NewDriveLetter U }
}
New-Item -ItemType Directory -Force U:\downloads, U:\projects, U:\Epic | Out-Null
icacls U:\ /grant 'humanoid:(OI)(CI)F' /T /C /Q | Out-Null
"data volume $vol on U: ($([math]::Round((Get-PSDrive U).Free / 1GB)) GB free)"
Stop-Transcript | Out-Null
