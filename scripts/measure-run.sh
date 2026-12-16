#!/usr/bin/env bash
# Measures and records an already-trained run, off the GPU ($0): the GPU only trains (scripts/remote/train-3b.sh leaves
# reports/runs/<id>/TRAINED and shuts down). Runs in GitHub Actions (measure-run.yml) or on the Mac as a fallback.
#  1. Downloads the candidate and the model it is compared with (the approved one it started from, or the NVIDIA tracker).
#  2. Measures ×5 per clip in MuJoCo (×10 for borderline skills, retarget/remeasure_borderline.py), records side-by-side clips (approved | new) and builds the report.
#  3. Uploads report and clips to S3 and marks DONE; run-pr.yml opens the PR.
# Usage: scripts/measure-run.sh [RUN_ID]   (no RUN_ID: the latest run with TRAINED and without DONE)
#        scripts/measure-run.sh 2026-12-06-base   -> baseline measurement of the approved model (no training)
#  SKIP_UPLOAD=1: stop after step 2 (the workflow refreshes its 1 h AWS credentials before uploading).
#  UPLOAD_ONLY=1 scripts/measure-run.sh RUN_ID: only step 3, for a run already measured on this machine.
set -euo pipefail
BUCKET=s3://humanoid-artifacts-611606529792
REPO="$(cd "$(dirname "$0")/.." && pwd)"; cd "$REPO"
P=(); [[ -n "${GITHUB_ACTIONS:-}" ]] || P=(--profile humanoid)  # in Actions, OIDC
PY="${PY_BIN:-$REPO/phase0_basics/.venv/bin/python}"
export PY_BIN="$PY" PM_ROOT="${PM_ROOT:-$REPO/third_party/ProtoMotions}"
NVIDIA_CKPT="data/pretrained_models/motion_tracker/anatomic_soma_bones_fsq/inference_last.ckpt"  # relative to ProtoMotions
s3() { aws s3 "$@" "${P[@]}" --only-show-errors; }

upload() {  # step 3: report and clips to S3, DONE marker
  echo "== [3/3] uploading report and clips $(date +%T)"
  s3 sync "reports/runs/$1/" "$BUCKET/reports/runs/$1/report/"
  s3 sync "$REPO/data/run-$1/media/runs/$1/" "$BUCKET/reports/runs/$1/media/"
  date -u +%FT%TZ | aws s3 cp "${P[@]}" - "$BUCKET/reports/runs/$1/DONE" --only-show-errors
  echo "== UPLOADED ($1)"
}
if [[ -n "${UPLOAD_ONLY:-}" ]]; then
  [[ -n "${1:-}" ]] || { echo "UPLOAD_ONLY needs a RUN_ID"; exit 1; }
  upload "$1"; exit 0
fi

RUN_ID="${1:-}"
if [[ -z "$RUN_ID" ]]; then
  for id in $(aws s3 ls "${P[@]}" "$BUCKET/reports/runs/" | awk '/PRE/ {print $2}' | tr -d / | sort -r); do
    aws s3 ls "${P[@]}" "$BUCKET/reports/runs/$id/TRAINED" >/dev/null 2>&1 || continue
    aws s3 ls "${P[@]}" "$BUCKET/reports/runs/$id/DONE" >/dev/null 2>&1 && continue
    RUN_ID="$id"; break
  done
  [[ -n "$RUN_ID" ]] || { echo "No trained run is waiting to be measured."; exit 0; }
fi
aws s3 ls "${P[@]}" "$BUCKET/reports/runs/$RUN_ID/DONE" >/dev/null 2>&1 && { echo "$RUN_ID already has DONE"; exit 0; }
echo "== run $RUN_ID"
D="$REPO/data/run-$RUN_ID"; mkdir -p "$D"
LABEL="Phase 3b: tracker fine-tuning on CMU clips"
if [[ "$RUN_ID" == *-base ]]; then
  # Baseline measurement: the APPROVED model, untrained, on all of today's measured clips. It lets new skills
  # from configs/skills_cmu.yaml enter the checklist even when no run improves (batch 2 of 2026-11-24 was never
  # officially measured). There is no new candidate: promote-run does not change the approved model.
  s3 sync "$BUCKET/checkpoints/3b/approved/" "$D/" --exclude "last.ckpt" --exclude "lightning_logs/*"
  LABEL="Baseline measurement: approved model, untrained, all measured clips"
else
  s3 sync "$BUCKET/checkpoints/3b/candidates/$RUN_ID/" "$D/" --exclude "last.ckpt" --exclude "lightning_logs/*"
fi
[[ -d data/cmu_motions/un_pie ]] || s3 sync "$BUCKET/data/cmu_motions/" data/cmu_motions/
s3 cp "$BUCKET/reports/runs/$RUN_ID/TRAINED" "$D/trained.json" 2>/dev/null || echo '{}' > "$D/trained.json"

# What it is compared with: the approved model (the run's starting point) or, if none, the NVIDIA tracker.
prev_run=$(aws s3 cp "${P[@]}" "$BUCKET/checkpoints/3b/approved.json" - 2>/dev/null \
  | "$PY" -c "import json,sys;print(json.load(sys.stdin)['run_id'])" 2>/dev/null || true)
if [[ -n "$prev_run" && "$prev_run" != "$RUN_ID" ]]; then
  s3 sync "$BUCKET/checkpoints/3b/approved/" "$D/prev/" --exclude "last.ckpt" --exclude "lightning_logs/*"
  PREV_CKPT="$D/prev/inference_last.ckpt"; PREV_LABEL="approved model ($prev_run)"
else
  prev_run=2026-11-22-base; PREV_CKPT="$NVIDIA_CKPT"; PREV_LABEL="NVIDIA tracker"
fi
s3 cp "$BUCKET/reports/runs/$prev_run/report/eval.json" "$D/prev_eval.json"

# GPU cost: the instance in the cost guard ledger that started right before the run.
cost=$(aws s3 cp "${P[@]}" "$BUCKET/guard/ledger.json" - 2>/dev/null | "$PY" -c "
import json, sys, datetime as dt
run = dt.datetime.strptime('$RUN_ID', '%Y-%m-%d-%H%M').replace(tzinfo=dt.timezone.utc)
best = None
for i in json.load(sys.stdin)['instances'].values():
    gap = (run - dt.datetime.fromisoformat(i['launch'])).total_seconds()
    if 0 <= gap < 1800 and (best is None or gap < best[0]): best = (gap, i)
print(f\"≈ \${best[1]['cost_usd']:.2f} ({best[1]['type']} spot, {best[1]['hours']*60:.0f} min; measurement and clips off the GPU, \$0)\" if best else '—')
" 2>/dev/null || echo "—")
read -r train_min steps < <("$PY" -c "import json;d=json.load(open('$D/trained.json'));print(d.get('train_min','?'),d.get('steps','?'))")

export CHECKPOINT="$D/inference_last.ckpt"
t0=$(date +%s)
echo "== [1/3] measuring ×5 per clip $(date +%T)"
REPEATS=5 WORKERS="${WORKERS:-10}" "$PY" retarget/eval_repeat.py "repeat_$RUN_ID"
echo "== [1b/3] second measurement of borderline skills $(date +%T)"
REPEATS=5 WORKERS="${WORKERS:-10}" "$PY" retarget/remeasure_borderline.py "data/cmu_motions/repeat_$RUN_ID.json" "$D/prev_eval.json"
echo "== [2/3] comparison clips $(date +%T)"
MEDIA="$D/media"; rm -rf "$MEDIA"
WORKERS="${WORKERS:-8}" "$PY" retarget/make_run_report.py --eval "data/cmu_motions/repeat_$RUN_ID.json" --run-id "$RUN_ID" \
  --label "$LABEL" --media-dir "$MEDIA" --cost "$cost" \
  --notes "Starts from: $PREV_LABEL. Trained $train_min min (cumulative steps: $steps)." \
  --prev-checkpoint "$PREV_CKPT" --train-status "$D/safe_train.json" --prev-eval "$D/prev_eval.json"
cp "data/cmu_motions/repeat_$RUN_ID.json" "reports/runs/$RUN_ID/eval.json"
echo "== MEASURED ($RUN_ID) in $(( ($(date +%s) - t0) / 60 )) min"
echo "run_id=$RUN_ID" >> "${GITHUB_OUTPUT:-/dev/null}"
[[ -n "${SKIP_UPLOAD:-}" ]] || upload "$RUN_ID"
