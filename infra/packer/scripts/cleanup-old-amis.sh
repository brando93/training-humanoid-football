#!/usr/bin/env bash
# Keeps only the N most recent humanoid-trainer AMIs and deletes the rest with their snapshots.
# Each old AMI costs ~$3/month in snapshots, so by default only 1 is kept.
# Usage: ./cleanup-old-amis.sh [N]   (asks for confirmation before deleting)
# Compatible with macOS bash 3.2.
set -euo pipefail

KEEP="${1:-1}"
export AWS_PROFILE="${AWS_PROFILE:-humanoid}" AWS_REGION="${AWS_REGION:-us-east-1}"

all=$(aws ec2 describe-images --owners self \
  --filters "Name=name,Values=humanoid-trainer-*" \
  --query 'sort_by(Images,&CreationDate)[].ImageId' --output text | tr '\t' '\n' | sed '/^$/d')
total=$(printf '%s\n' "$all" | sed '/^$/d' | wc -l | tr -d ' ')
drop=$(( total > KEEP ? total - KEEP : 0 ))

if [[ "$drop" -eq 0 ]]; then
  echo "Nothing to delete ($total AMIs, keeping the $KEEP most recent)."
  exit 0
fi

old=$(printf '%s\n' "$all" | head -n "$drop")
echo "These AMIs and their snapshots will be deleted:"
echo "$old"
read -r -p "Confirm? (type 'yes'): " ok
[[ "$ok" == "yes" ]] || { echo "Cancelled."; exit 1; }

for ami in $old; do
  snaps=$(aws ec2 describe-images --image-ids "$ami" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text)
  aws ec2 deregister-image --image-id "$ami"
  for s in $snaps; do aws ec2 delete-snapshot --snapshot-id "$s"; done
  echo "Deleted $ami ($snaps)"
done
