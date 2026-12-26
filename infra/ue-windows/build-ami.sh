#!/usr/bin/env bash
# Builds the Windows Unreal workstation AMI (humanoid-ue-win-<stamp>) with plain AWS calls, no Packer:
#   1. launches an ON-DEMAND GPU instance from the latest Windows Server 2022 image (the NVIDIA driver installs only
#      with the GPU present; on-demand avoids waiting for spot capacity), tagged Purpose=ami-build so its boot task
#      never touches the data volume, and with MaxRunMin so the cost guard also watches it;
#   2. runs provision.ps1 through SSM (no inbound ports), reboots, runs finalize.ps1 (GPU + DCV checks);
#   3. stops it, creates the AMI, terminates it (also on any error) and deletes older humanoid-ue-win AMIs.
# Cost: ~45-75 min of g4dn.xlarge Windows on-demand (~$0.71/h) => ~$0.60-0.90 per build.
# Usage: make ue-ami        (UE_BUILD_TYPES="g6.xlarge" make ue-ami to choose the instance types)
set -euo pipefail
P=(--profile humanoid --region us-east-1)
B=humanoid-artifacts-611606529792
HERE=$(cd "$(dirname "$0")" && pwd)
"$HERE/../../scripts/check-aws-account.sh" >/dev/null
read -r -a TYPES <<<"${UE_BUILD_TYPES:-g4dn.xlarge g6.xlarge g5.xlarge}"
log() { echo "==> $(date +%H:%M) $*" >&2; }

if b=$(aws ssm get-parameter "${P[@]}" --name /humanoid/guard/blocked --query Parameter.Value --output text 2>/dev/null); then
  echo "COST GUARD ACTIVE: $b" >&2; exit 2
fi
BASE=$(aws ssm get-parameter "${P[@]}" --name /aws/service/ami-windows-latest/Windows_Server-2022-English-Full-Base \
  --query Parameter.Value --output text)
SG=$(aws ec2 describe-security-groups "${P[@]}" --filters Name=group-name,Values=humanoid-trainer --query 'SecurityGroups[0].GroupId' --output text)
read -r -a SUBNETS <<<"$(aws ec2 describe-subnets "${P[@]}" --filters 'Name=tag:Name,Values=humanoid-public-*' --query 'Subnets[].SubnetId' --output text)"
log "base image $BASE; uploading the scripts to s3://$B/code/ue-windows/"
aws s3 sync "$HERE" "s3://$B/code/ue-windows/" "${P[@]}" --exclude '*' --include '*.ps1' --delete --only-show-errors

ID=""; ERR=$(mktemp)
cleanup() {
  rm -f "$ERR"
  if [[ -n "$ID" ]]; then
    log "terminating build instance $ID"
    aws ec2 terminate-instances "${P[@]}" --instance-ids "$ID" >/dev/null || true
  fi
}
trap cleanup EXIT

for T in "${TYPES[@]}"; do
  for S in "${SUBNETS[@]}"; do
    if ID=$(aws ec2 run-instances "${P[@]}" --image-id "$BASE" --instance-type "$T" --subnet-id "$S" \
        --security-group-ids "$SG" --associate-public-ip-address --iam-instance-profile Name=humanoid-ue \
        --instance-initiated-shutdown-behavior stop \
        --metadata-options HttpTokens=required,HttpEndpoint=enabled,HttpPutResponseHopLimit=2,InstanceMetadataTags=enabled \
        --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=80,VolumeType=gp3,DeleteOnTermination=true,Encrypted=true}' \
        --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=humanoid-ue},{Key=Project,Value=humanoid},{Key=Purpose,Value=ami-build},{Key=MaxRunMin,Value=120}]' \
          'ResourceType=volume,Tags=[{Key=Name,Value=humanoid-ue-build},{Key=Project,Value=humanoid}]' \
        --query 'Instances[0].InstanceId' --output text 2>"$ERR"); then
      break 2
    fi
    ID=""; log "  $T in $S: $(grep -oE '\(([A-Za-z]+)\)' "$ERR" | head -1)"
  done
done
[[ -n "$ID" ]] || { echo "Could not launch any of: ${TYPES[*]}" >&2; exit 1; }
log "build instance $ID ($T); waiting for SSM (Windows first boot ~5-10 min)"
aws ec2 wait instance-running "${P[@]}" --instance-ids "$ID"

ssm_online() {
  for _ in $(seq 1 90); do
    [[ "$(aws ssm describe-instance-information "${P[@]}" --filters "Key=InstanceIds,Values=$ID" \
      --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null)" == Online ]] && return 0
    sleep 10
  done
  echo "SSM agent never came online on $ID" >&2; return 1
}

# Runs PowerShell lines on the instance through SSM; prints the output; fails unless it ends with the marker.
run_ps() {
  local marker="$1" timeout="$2"; shift 2
  local params c st out
  params=$(jq -nc --arg t "$timeout" '{executionTimeout: [$t], commands: $ARGS.positional}' --args "$@")
  c=$(aws ssm send-command "${P[@]}" --instance-ids "$ID" --document-name AWS-RunPowerShellScript \
    --timeout-seconds 600 --parameters "$params" --query Command.CommandId --output text)
  until st=$(aws ssm get-command-invocation "${P[@]}" --command-id "$c" --instance-id "$ID" --query Status --output text 2>/dev/null) \
    && [[ "$st" != InProgress && "$st" != Pending && "$st" != Delayed ]]; do sleep 15; done
  out=$(aws ssm get-command-invocation "${P[@]}" --command-id "$c" --instance-id "$ID" \
    --query '[StandardOutputContent,StandardErrorContent]' --output text)
  echo "$out" | grep -E '^==>|WARN|rror' >&2 || true
  if [[ "$st" != Success ]] || ! grep -q "$marker" <<<"$out"; then
    echo "$out" >&2; echo "FAILED ($st)" >&2; return 1
  fi
}

ssm_online
log "provisioning (driver, DCV, AWS CLI, Firefox, tasks; ~20-40 min)"
run_ps PROVISION_OK 5400 \
  "\$env:HUMANOID_BUCKET = '$B'" \
  "Read-S3Object -BucketName $B -Key code/ue-windows/provision.ps1 -File C:\\humanoid-provision.ps1 -Region us-east-1 | Out-Null" \
  "& C:\\humanoid-provision.ps1"

log "rebooting (driver + auto-logon)"
aws ec2 reboot-instances "${P[@]}" --instance-ids "$ID"
sleep 120
ssm_online
log "checking GPU and DCV"
run_ps FINALIZE_OK 900 "Remove-Item C:\\humanoid-provision.ps1 -ErrorAction SilentlyContinue" "& C:\\humanoid-ue\\finalize.ps1"

log "stopping and creating the AMI"
aws ec2 stop-instances "${P[@]}" --instance-ids "$ID" >/dev/null
aws ec2 wait instance-stopped "${P[@]}" --instance-ids "$ID"
NAME="humanoid-ue-win-$(date -u +%Y%m%d-%H%M)"
AMI=$(aws ec2 create-image "${P[@]}" --instance-id "$ID" --name "$NAME" \
  --description "Unreal workstation: Windows Server 2022 + NVIDIA GRID + Amazon DCV (no Unreal)" \
  --tag-specifications "ResourceType=image,Tags=[{Key=Name,Value=$NAME},{Key=Project,Value=humanoid}]" \
    "ResourceType=snapshot,Tags=[{Key=Name,Value=$NAME},{Key=Project,Value=humanoid}]" \
  --query ImageId --output text)
until [[ "$(aws ec2 describe-images "${P[@]}" --image-ids "$AMI" --query 'Images[0].State' --output text)" == available ]]; do
  [[ "$(aws ec2 describe-images "${P[@]}" --image-ids "$AMI" --query 'Images[0].State' --output text)" == failed ]] && { echo "AMI $AMI failed" >&2; exit 1; }
  sleep 30
done
log "AMI $AMI ($NAME) available"

# Keep only the newest Windows workstation AMI (~$4/month each).
for old in $(aws ec2 describe-images "${P[@]}" --owners self --filters 'Name=name,Values=humanoid-ue-win-*' \
    --query "Images[?ImageId!='$AMI'].ImageId" --output text); do
  snaps=$(aws ec2 describe-images "${P[@]}" --image-ids "$old" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text)
  log "deleting older AMI $old ($snaps)"
  aws ec2 deregister-image "${P[@]}" --image-id "$old"
  for s in $snaps; do aws ec2 delete-snapshot "${P[@]}" --snapshot-id "$s"; done
done
log "done: make ue-start"
