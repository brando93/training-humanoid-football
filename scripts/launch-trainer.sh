#!/usr/bin/env bash
# Launches ONE spot GPU instance from the humanoid-trainer launch template, trying zones until it finds capacity.
# The template already sets: one-time spot, terminate on shutdown, forced shutdown at 90 min, ephemeral disk.
# Usage: scripts/launch-trainer.sh g6.2xlarge          -> empty instance (tests), prints the instance-id
#        scripts/launch-trainer.sh g6.2xlarge --run    -> daily run (scripts/remote/userdata-train.sh)
#        CODE_KEY=code/dev/x.tar.gz ... --run           -> run with a code package other than main
#        RUN_MODE=preflight TRAIN_MIN=8 ... --run        -> short GPU test (curve + KL, no measuring or recording)
#        RECIPE=lr_5x_lower ... --run                    -> forces a recipe from configs/recipes.yaml
set -euo pipefail
TYPE="${1:?instance type, e.g. g6.2xlarge}"
MODE="${2:-}"
P=(--profile humanoid --region us-east-1)
[[ "${GITHUB_ACTIONS:-}" == "true" ]] && P=(--region us-east-1)  # in Actions: OIDC credentials
"$(dirname "$0")/check-aws-account.sh" >/dev/null
# Cost guard (infra/guard/cost_guard.py): if active, nothing is launched.
if b=$(aws ssm get-parameter "${P[@]}" --name /humanoid/guard/blocked --query Parameter.Value --output text 2>/dev/null); then
  echo "COST GUARD ACTIVE: $b" >&2
  echo "The daily block lifts by itself tomorrow (UTC). To lift it by hand: aws ssm delete-parameter --name /humanoid/guard/blocked --profile humanoid" >&2
  exit 2
fi
aws s3 cp s3://humanoid-artifacts-611606529792/guard/ledger.json - "${P[@]}" 2>/dev/null \
  | jq -r '.summary | "GPU spend today $\(.gpu_today_usd) | month $\(.gpu_month_usd) | bill $\(.bill_month_usd)"' >&2 || true
running=$(aws ec2 describe-instances "${P[@]}" --filters Name=tag:Name,Values=humanoid-trainer \
  Name=instance-state-name,Values=pending,running --query 'length(Reservations[].Instances[])' --output text)
[[ "$running" == "0" ]] || { echo "$running humanoid-trainer instance(s) already running; not launching another." >&2; exit 1; }
ERR=$(mktemp); UD=$(mktemp); trap 'rm -f "$ERR" "$UD"' EXIT
UD_ARGS=()
if [[ "$MODE" == "--run" ]]; then
  { head -1 "$(dirname "$0")/remote/userdata-train.sh"
    echo "export CODE_KEY=${CODE_KEY:-code/latest.tar.gz}"
    [[ -n "${RECIPE:-}" ]] && echo "export RECIPE=$RECIPE"
    [[ -n "${RUN_MODE:-}" ]] && echo "export RUN_MODE=$RUN_MODE TRAIN_MIN=${TRAIN_MIN:-35} FT_EVAL_EVERY=${FT_EVAL_EVERY:-5} WARMUP_EPOCHS=${WARMUP_EPOCHS:-10}"
    tail -n +2 "$(dirname "$0")/remote/userdata-train.sh"; } > "$UD"
  UD_ARGS=(--user-data "file://$UD")
fi
SG=$(aws ec2 describe-security-groups "${P[@]}" --filters Name=group-name,Values=humanoid-trainer --query 'SecurityGroups[0].GroupId' --output text)
# Zones sorted by the current spot price of this type.
mapfile -t AZS < <(aws ec2 describe-spot-price-history "${P[@]}" --instance-types "$TYPE" --product-descriptions Linux/UNIX \
  --start-time "$(date -u +%Y-%m-%dT%H:%M:%S)" --query 'SpotPriceHistory[].[SpotPrice,AvailabilityZone]' --output text | sort -n | awk '{print $2}')
for az in "${AZS[@]}"; do
  SUB=$(aws ec2 describe-subnets "${P[@]}" --filters "Name=tag:Name,Values=humanoid-public-$az" --query 'Subnets[0].SubnetId' --output text)
  [[ "$SUB" == "None" ]] && continue
  # shellcheck disable=SC2016  # $Latest is literal: the latest template version
  if id=$(aws ec2 run-instances "${P[@]}" --launch-template 'LaunchTemplateName=humanoid-trainer,Version=$Latest' \
      --instance-type "$TYPE" "${UD_ARGS[@]}" --network-interfaces "DeviceIndex=0,SubnetId=$SUB,Groups=$SG,AssociatePublicIpAddress=true,DeleteOnTermination=true" \
      --query 'Instances[0].InstanceId' --output text 2>"$ERR"); then
    echo "Launched $id ($TYPE) in $az" >&2; echo "$id"; exit 0
  fi
  echo "$az: $(grep -oE '\(([A-Za-z]+)\)' "$ERR" | head -1)" >&2
done
echo "No $TYPE spot capacity in any zone with a subnet." >&2; exit 1
