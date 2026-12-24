#!/usr/bin/env bash
# Every 5 min: if no DCV viewer is connected (the SSM tunnel shows up as a local TCP connection to 8443)
# and no job holds /run/humanoid-ue/busy, for longer than the IdleMin tag, shut down (= terminate).
set -euo pipefail
T=$(curl -sfX PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 60")
IDLE=$(curl -sf -H "X-aws-ec2-metadata-token: $T" http://169.254.169.254/latest/meta-data/tags/instance/IdleMin || echo 30)
S=/run/humanoid-ue/last_active
mkdir -p /run/humanoid-ue; [[ -f $S ]] || date +%s > $S
if [[ -n "$(ss -Htn state established '( sport = :8443 )')" || -e /run/humanoid-ue/busy ]]; then
  date +%s > $S
elif (( $(date +%s) - $(cat $S) > IDLE * 60 )); then
  shutdown -h now "humanoid-ue: idle for more than $IDLE min"
fi
