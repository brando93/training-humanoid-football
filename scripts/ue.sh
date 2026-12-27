#!/usr/bin/env bash
# Unreal workstation on AWS: a Windows spot GPU that dies after each session + a persistent data volume (U:).
# Usage: scripts/ue.sh start [types...]        launches the session: tries each type in the data volume's zone
#                                              (default: g4dn.2xlarge, g4dn.xlarge, g6.xlarge, g5.xlarge), spot
#        scripts/ue.sh connect                 opens the desktop: SSM tunnel to DCV -> https://localhost:8443
#        scripts/ue.sh stop                    ends the session (terminates the instance; the data volume stays)
#        scripts/ue.sh status                  live session, data volume and today's GPU spend
# The session also ends by itself after the MaxRunMin tag (4 h) or 30 min with nobody connected.
set -euo pipefail
P=(--profile humanoid --region us-east-1)
"$(dirname "$0")/check-aws-account.sh" >/dev/null
live() {
  aws ec2 describe-instances "${P[@]}" --filters Name=tag:Name,Values=humanoid-ue \
    Name=instance-state-name,Values=pending,running --query 'Reservations[].Instances[].InstanceId' --output text
}
spend() {
  aws s3 cp s3://humanoid-artifacts-611606529792/guard/ledger.json - "${P[@]}" 2>/dev/null \
    | jq -r '.summary | "GPU spend today $\(.gpu_today_usd) | month $\(.gpu_month_usd) | bill $\(.bill_month_usd)"' || true
}

case "${1:-}" in
start)
  shift
  TYPES=("${@:-}"); [[ -n "${TYPES[0]}" ]] || TYPES=(g4dn.2xlarge g4dn.xlarge g6.xlarge g5.xlarge)
  if b=$(aws ssm get-parameter "${P[@]}" --name /humanoid/guard/blocked --query Parameter.Value --output text 2>/dev/null); then
    echo "COST GUARD ACTIVE: $b" >&2; exit 2
  fi
  [[ -z "$(live)" ]] || { echo "A session is already running: $(live). Use: make ue-connect" >&2; exit 1; }
  VOL=$(aws ssm get-parameter "${P[@]}" --name /humanoid/ue/volume_id --query Parameter.Value --output text)
  AZ=$(aws ec2 describe-volumes "${P[@]}" --volume-ids "$VOL" --query 'Volumes[0].AvailabilityZone' --output text)
  SUB=$(aws ec2 describe-subnets "${P[@]}" --filters "Name=tag:Name,Values=humanoid-public-$AZ" --query 'Subnets[0].SubnetId' --output text)
  SG=$(aws ec2 describe-security-groups "${P[@]}" --filters Name=group-name,Values=humanoid-trainer --query 'SecurityGroups[0].GroupId' --output text)
  AMI=$(aws ec2 describe-images "${P[@]}" --owners self --filters "Name=name,Values=humanoid-ue-win-*" Name=state,Values=available \
    --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
  [[ "$AMI" != "None" ]] || { echo "No humanoid-ue-win AMI yet: run make ue-ami first." >&2; exit 1; }
  spend >&2
  ERR=$(mktemp); trap 'rm -f "$ERR"' EXIT
  ID=""
  for TYPE in "${TYPES[@]}"; do
    PRICE=$(aws ec2 describe-spot-price-history "${P[@]}" --instance-types "$TYPE" --availability-zone "$AZ" \
      --product-descriptions Windows --start-time "$(date -u +%Y-%m-%dT%H:%M:%S)" --query 'SpotPriceHistory[0].SpotPrice' --output text)
    echo "Trying spot $TYPE in $AZ (\$$PRICE/h)..." >&2
    # shellcheck disable=SC2016  # $Latest is literal: the latest template version
    if ID=$(aws ec2 run-instances "${P[@]}" --launch-template 'LaunchTemplateName=humanoid-ue,Version=$Latest' \
        --image-id "$AMI" --instance-type "$TYPE" \
        --block-device-mappings 'DeviceName=/dev/sda1,Ebs={VolumeSize=80,VolumeType=gp3,DeleteOnTermination=true,Encrypted=true}' \
        --network-interfaces "DeviceIndex=0,SubnetId=$SUB,Groups=$SG,AssociatePublicIpAddress=true,DeleteOnTermination=true" \
        --query 'Instances[0].InstanceId' --output text 2>"$ERR"); then
      break
    fi
    ID=""; echo "  $(grep -oE '\(([A-Za-z]+)\)' "$ERR" | head -1)" >&2
  done
  [[ -n "$ID" ]] || { echo "No spot capacity in $AZ for: ${TYPES[*]}. Retry later or pass other types." >&2; exit 1; }
  echo "Launched $ID. Waiting for Windows to boot (~5-8 min)..." >&2
  aws ec2 wait instance-running "${P[@]}" --instance-ids "$ID"
  for _ in $(seq 1 60); do
    st=$(aws ssm describe-instance-information "${P[@]}" --filters "Key=InstanceIds,Values=$ID" \
      --query 'InstanceInformationList[0].PingStatus' --output text 2>/dev/null || true)
    [[ "$st" == "Online" ]] && break
    sleep 10
  done
  echo "Ready. Open the desktop with: make ue-connect (if it shows 'connecting', wait 1-2 min: the data volume is attaching)" >&2
  ;;
connect)
  ID=$(live); [[ -n "$ID" ]] || { echo "No session running: make ue-start" >&2; exit 1; }
  command -v session-manager-plugin >/dev/null || { echo "Missing: brew install --cask session-manager-plugin" >&2; exit 1; }
  echo "Tunnel open. In the browser: https://localhost:8443 (accept the self-signed certificate)." >&2
  echo "Keep this terminal open while you work; Ctrl-C closes the tunnel (the session ends 30 min later)." >&2
  (sleep 4; open https://localhost:8443 2>/dev/null || true) &
  aws ssm start-session "${P[@]}" --target "$ID" --document-name AWS-StartPortForwardingSession \
    --parameters '{"portNumber":["8443"],"localPortNumber":["8443"]}'
  ;;
stop)
  ID=$(live); [[ -n "$ID" ]] || { echo "No session running."; exit 0; }
  echo "Save your work in Unreal first (File > Save All)." >&2
  read -r -p "Terminate $ID? The data volume (U:) is kept. (yes/no): " ok
  [[ "$ok" == "yes" ]] || { echo "Cancelled."; exit 1; }
  aws ec2 terminate-instances "${P[@]}" --instance-ids "$ID" --query 'TerminatingInstances[].InstanceId' --output text
  ;;
status)
  ID=$(live)
  echo "Session: ${ID:-none}"
  VOL=$(aws ssm get-parameter "${P[@]}" --name /humanoid/ue/volume_id --query Parameter.Value --output text 2>/dev/null || echo "?")
  aws ec2 describe-volumes "${P[@]}" --volume-ids "$VOL" --query 'Volumes[0].[VolumeId,Size,State,AvailabilityZone]' --output text 2>/dev/null \
    | awk '{print "Data volume: "$1" "$2" GB "$3" ("$4")"}' || echo "Data volume: not created yet"
  spend
  ;;
*) sed -n 2,7p "$0"; exit 1 ;;
esac
