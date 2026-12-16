#!/usr/bin/env bash
# Polls S3 every 2 min for a trained, not yet measured run; when it finds one it starts measure-run and writes
# found=1 to $GITHUB_OUTPUT. Usage: await-trained.sh <max polls>. Always exits 0: the workflow decides what to do.
set -euo pipefail
for _ in $(seq 1 "${1:?max polls}"); do
  for id in $(aws s3 ls "s3://$BUCKET/reports/runs/" | awk '/PRE/ {print $2}' | tr -d / | sort -r | head -5); do
    aws s3 ls "s3://$BUCKET/reports/runs/$id/TRAINED" >/dev/null 2>&1 || continue
    aws s3 ls "s3://$BUCKET/reports/runs/$id/DONE" >/dev/null 2>&1 && continue
    echo "Trained: $id. Starting measure-run." | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
    gh workflow run measure-run.yml --ref main --repo "$GITHUB_REPOSITORY"
    echo "found=1" >> "${GITHUB_OUTPUT:-/dev/null}"
    exit 0
  done
  sleep 120
done
