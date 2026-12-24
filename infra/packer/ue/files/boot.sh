#!/usr/bin/env bash
# Runs at every boot, before the desktop starts: schedules the forced shutdown, configures X for the GPU and
# attaches + mounts the persistent data volume at /ue.
set -euo pipefail
log() { echo "humanoid-ue: $*"; }
T=$(curl -sfX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
md() { curl -sf -H "X-aws-ec2-metadata-token: $T" "http://169.254.169.254/latest/meta-data/$1"; }
IID=$(md instance-id)
REGION=$(md placement/region)
MAXMIN=$(md tags/instance/MaxRunMin || echo 240)

# 1. Cost safeguard first: shutdown = terminate (launch template).
shutdown -h +"$MAXMIN" "humanoid-ue: maximum session time reached"
mkdir -p /run/humanoid-ue && date +%s > /run/humanoid-ue/last_active

# 2. X on the NVIDIA GPU with a virtual monitor (no physical display).
if nvidia-smi -L >/dev/null 2>&1; then
  nvidia-xconfig --preserve-busid --enable-all-gpus --connected-monitor=DFP-0 >/dev/null
fi

# 3. Persistent data volume.
VOL=$(aws ssm get-parameter --region "$REGION" --name /humanoid/ue/volume_id --query Parameter.Value --output text)
for _ in $(seq 1 60); do  # the previous session's volume may still be detaching
  st=$(aws ec2 describe-volumes --region "$REGION" --volume-ids "$VOL" --query 'Volumes[0].State' --output text)
  [[ "$st" == "available" ]] && break
  sleep 5
done
aws ec2 attach-volume --region "$REGION" --volume-id "$VOL" --instance-id "$IID" --device /dev/sdf >/dev/null
DEV="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${VOL/-/}"
for _ in $(seq 1 60); do [[ -e "$DEV" ]] && break; sleep 2; done
[[ -e "$DEV" ]] || { log "data volume $VOL did not appear"; exit 1; }
# Format ONLY a brand-new volume: no filesystem type AND raw content reported as plain data.
if [[ -z "$(lsblk -no FSTYPE "$DEV")" ]] && file -sL "$DEV" | grep -q ': data$'; then
  log "new volume: creating ext4"
  mkfs.ext4 -q -L uedata "$DEV"
fi
mkdir -p /ue
mount -o noatime "$DEV" /ue
chown ubuntu:ubuntu /ue
# Browser downloads go to the data volume: the root disk has only ~25 GB free and Unreal's zip is bigger.
install -d -o ubuntu -g ubuntu /ue/downloads
rm -rf /home/ubuntu/Downloads && ln -s /ue/downloads /home/ubuntu/Downloads && chown -h ubuntu:ubuntu /home/ubuntu/Downloads
log "data volume $VOL mounted at /ue ($(df -h /ue | awk 'NR==2{print $4}') free)"
