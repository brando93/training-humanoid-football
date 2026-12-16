#!/usr/bin/env bash
# Phase 3b run on the GPU instance (started by user data; see scripts/remote/userdata-train.sh).
#  1. Starts from the latest APPROVED model (s3://.../checkpoints/3b/approved/, the one Brandon accepted by merging);
#     if there is none, starts from the NVIDIA tracker (warm start).
#  2. Trains TRAIN_MIN minutes on the training clips (TRAIN_SET, packed by retarget/pack_training_set.py).
#  3. If it improved, uploads the candidate and marks TRAINED. Shuts down: the GPU only trains.
#  4. MuJoCo measurement and clips are CPU work: GitHub Actions does them (measure-run.yml, $0) and leaves DONE;
#     then run-pr.yml opens the PR for review.
# The instance never touches GitHub. The forced shutdown (90 min) and the cost guard stay active.
set -uo pipefail
TRAIN_MIN="${TRAIN_MIN:-35}"  # startup ~13 + train 35 + upload ~2 = ~50 min, far from the forced shutdown (90)
BUCKET=humanoid-artifacts-611606529792
RUN_ID="${RUN_ID:-$(date -u +%Y-%m-%d-%H%M)}"
ROOT=/opt/humanoid
REPO="$ROOT/repo"
LOG="$ROOT/run-$RUN_ID.log"
exec > >(tee -a "$LOG") 2>&1
s3() { aws s3 "$@" --only-show-errors; }
ts() { echo "== [$(date -u +%T)] $*"; }  # phase marker: shows where startup time goes
# Startup cache (E1): Warp/Triton/inductor kernels, the converted USD and the Kit cache. They are compiled on the GPU,
# so they cannot live in the AMI (built on CPU). The first run on a new AMI+GPU uploads it; later runs
# download it. Key = AMI + GPU: another AMI or GPU builds its own. On failure, it recompiles as before.
export TORCHINDUCTOR_CACHE_DIR=/root/.cache/torchinductor TRITON_CACHE_DIR=/root/.cache/triton
SITES=("$ROOT"/venv/lib/python3*/site-packages); SITE=${SITES[0]}
CACHE_DIRS=(/root/.cache/warp /root/.cache/protomotions /root/.cache/torchinductor /root/.cache/triton
            /root/.cache/ov /root/.local/share/ov "$SITE/isaacsim/kit/cache" "$SITE/isaacsim/kit/data")
ami=$(TOKEN=$(curl -s -X PUT -H "X-aws-ec2-metadata-token-ttl-seconds: 60" http://169.254.169.254/latest/api/token) \
      && curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/ami-id)
gpu=$(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null | head -1 | tr -c 'A-Za-z0-9\n' '-' | tr -s '-')
CACHE_KEY="s3://$BUCKET/checkpoints/cache/startup/${ami:-no-ami}-${gpu:-no-gpu}.tar.gz"
CACHE_HIT=0
save_cache() {  # only if there was no cache and training actually ran (Warp kernels exist)
  [[ "$CACHE_HIT" == "0" && -d /root/.cache/warp && "${NO_CACHE_SAVE:-}" != "1" ]] || return 0
  local keep=() d
  for d in "${CACHE_DIRS[@]}"; do  # nothing over 3 GB: the cache must download in seconds
    [[ -d "$d" ]] && (( $(du -sm "$d" | cut -f1) < 3000 )) && keep+=("$d")
  done
  du -sh "${keep[@]}" 2>/dev/null
  tar -czf /tmp/startup-cache.tar.gz -P "${keep[@]}" && s3 cp /tmp/startup-cache.tar.gz "$CACHE_KEY" \
    && ts "startup cache uploaded ($(du -h /tmp/startup-cache.tar.gz | cut -f1)) to $CACHE_KEY"
}
finish() {  # whatever happens, the log reaches S3
  save_cache
  s3 cp "$LOG" "s3://$BUCKET/logs/runs/$RUN_ID.log"
}
trap finish EXIT
echo "== run $RUN_ID | training $TRAIN_MIN min | $(date -u)"
# shellcheck disable=SC1091  # only exists on the AMI
source "$ROOT/env.sh"
[[ "${OMNI_KIT_ACCEPT_EULA:-}" == "YES" ]] || { echo "Isaac Sim EULA not accepted (SSM)"; exit 1; }

ts "code and data"
if aws s3 cp "$CACHE_KEY" /tmp/startup-cache.tar.gz --only-show-errors 2>/dev/null \
   && tar -xzf /tmp/startup-cache.tar.gz -P; then
  CACHE_HIT=1; ts "startup cache restored ($CACHE_KEY)"
else
  ts "no startup cache for this AMI+GPU: compiling and uploading it at the end"
fi
mkdir -p "$REPO" && s3 cp "s3://$BUCKET/${CODE_KEY:-code/latest.tar.gz}" /tmp/code.tar.gz && tar -xzf /tmp/code.tar.gz -C "$REPO"
TRAIN_SET="${TRAIN_SET:-cmu_soma_train_v3.pt}"  # retarget/pack_training_set.py (v3: 196 clips, 2026-12-02; v2: 208)
s3 cp "s3://$BUCKET/data/$TRAIN_SET" "$ROOT/train_set.pt"
s3 sync "s3://$BUCKET/data/cmu_motions/" "$REPO/data/cmu_motions/"

# Rotating recipe (configs/recipes.yaml): with the same starting model and the same set, each rejected run moves
# on to the next recipe; it counts the runs with a RECIPE marker for that same combination.
approved_id=$(aws s3 cp "s3://$BUCKET/checkpoints/3b/approved.json" - 2>/dev/null \
  | python -c "import json,sys;print(json.load(sys.stdin)['run_id'])" 2>/dev/null || echo nvidia)
RKEY="$approved_id|$TRAIN_SET"
# A recipe not yet tried with this combination goes first, in file order; once all were tried, it rotates by count.
# (2026-12-16: inserting base_anchor at the top shifted the plain count, and lr_25x_lower_long_critic ran twice.)
tried=0 tried_names=""
for id in $(aws s3 ls "s3://$BUCKET/reports/runs/" | awk '/PRE/ {print $2}' | tr -d /); do
  r=$(aws s3 cp "s3://$BUCKET/reports/runs/$id/RECIPE" - 2>/dev/null) || continue
  [[ "${r#*|}" == "$RKEY" ]] && { tried=$((tried + 1)); tried_names="$tried_names ${r%%|*}"; }
done
keep_min="$TRAIN_MIN" keep_warm="${WARMUP_EPOCHS:-}"
eval "$(python - "$REPO/configs/recipes.yaml" "$tried" "${RECIPE:-}" "$tried_names" <<'PYEOF'
import shlex, sys, yaml
rs = yaml.safe_load(open(sys.argv[1]))["recipes"]
done = set(sys.argv[4].split())
pick = (next((r for r in rs if r["name"] == sys.argv[3]), None)
        or next((r for r in rs if r["name"] not in done), None)
        or rs[int(sys.argv[2]) % len(rs)])
for k, v in pick.items():
    print(f"export {'RECIPE' if k == 'name' else k}={shlex.quote(str(v))}")
PYEOF
)"
# In the short test the launcher's minutes and warm-up win; only the recipe's learning rates are tested.
if [[ "${RUN_MODE:-}" == "preflight" ]]; then TRAIN_MIN="$keep_min"; WARMUP_EPOCHS="${keep_warm:-$WARMUP_EPOCHS}"; fi
ts "recipe $RECIPE (attempt $((tried + 1)) with model $approved_id and $TRAIN_SET): actor ${FT_ACTOR_LR}/${FT_ACTOR_ADAM_LR}, warm-up $WARMUP_EPOCHS, $TRAIN_MIN min"
[[ "${RUN_MODE:-}" == "preflight" ]] || echo "$RECIPE|$RKEY" | aws s3 cp - "s3://$BUCKET/reports/runs/$RUN_ID/RECIPE" --only-show-errors

cd "$PROTOMOTIONS_ROOT" || exit 1
SAVE=results/fase3b
rm -rf "$SAVE"; mkdir -p "$SAVE"
if aws s3 ls "s3://$BUCKET/checkpoints/3b/approved/last.ckpt" >/dev/null 2>&1; then
  # Warm start (not resume): resuming inside $SAVE makes ProtoMotions use the first run's frozen config and
  # ignore --motion-file, so it looked for an old clip set that no longer exists (run 2026-11-25-0037).
  # With --checkpoint it loads only the weights and builds the config with the current clip set, same as from NVIDIA.
  ts "warm start from the latest approved model"
  mkdir -p "$ROOT/approved"
  s3 cp "s3://$BUCKET/checkpoints/3b/approved/last.ckpt" "$ROOT/approved/last.ckpt"
  PREV="approved"
  WARM=(--checkpoint "$ROOT/approved/last.ckpt")
else
  echo "== warm start from the NVIDIA tracker"
  PREV="nvidia"
  WARM=(--checkpoint data/pretrained_models/motion_tracker/anatomic_soma_bones_fsq/inference_last.ckpt)
fi

ts "training $TRAIN_MIN min (counted from the first epoch) with training/train_safe.py"
# Safe: frozen normalization, critic warmed up with the actor frozen, low learning rate (training/fase3b_finetune.py),
# evaluation every FT_EVAL_EVERY epochs, stop if it gets worse, and a time limit. timeout is only the hard backstop.
# A different seed every run: with the same one (0), the same starting model and the same data, two rejected runs
# came out identical to the fourth decimal (2026-11-27 and 2026-11-28): we paid twice for the same thing.
SEED="${SEED:-$(( $(date -u +%s) % 100000 ))}"
ts "seed $SEED"
t0=$(date +%s)
TRAIN_MIN="$TRAIN_MIN" timeout --signal=INT --kill-after=60 "$((TRAIN_MIN + 25))m" python "$REPO/training/train_safe.py" \
  --robot-name anatomic_soma --simulator isaaclab --experiment-path "$REPO/training/fase3b_finetune.py" \
  --motion-file "$ROOT/train_set.pt" --num-envs 2048 --batch-size 2048 \
  --experiment-name fase3b --headless --seed "$SEED" "${WARM[@]}"
echo "== training finished (exit $?) in $(( ($(date +%s) - t0) / 60 )) min"
cat "$SAVE/safe_train.json" 2>/dev/null
[[ -f "$SAVE/score_based.ckpt" ]] || { echo "No score_based.ckpt: nothing is uploaded"; exit 1; }
if [[ "${RUN_MODE:-}" == "preflight" ]]; then
  # Short GPU test: only the training curve and KL; no measuring, no videos, no candidate.
  python - "$SAVE" > "$ROOT/preflight.txt" <<'PYEOF'
import glob, json, sys
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator
d = sys.argv[1]
print(json.dumps(json.load(open(f"{d}/safe_train.json")), indent=1))
ea = EventAccumulator(glob.glob(f"{d}/lightning_logs/*/events*")[0]); ea.Reload()
for t in ["actor/approx_kl", "actor/clip_frac", "losses/critic_loss", "critic/explained_variance", "rewards/task_rewards"]:
    v = [round(x.value, 4) for x in ea.Scalars(t)]
    print(f"{t}: {v[:3]} ... {v[-3:]} (max {max(v)})")
PYEOF
  cat "$ROOT/preflight.txt"
  s3 cp "$ROOT/preflight.txt" "s3://$BUCKET/reports/preflight/$RUN_ID.txt"
  echo "== short test finished"; exit 0
fi
# The candidate is the run's BEST model, not the last one.
cp "$SAVE/score_based.ckpt" "$SAVE/last.ckpt"
cp "$SAVE/inference_score_based.ckpt" "$SAVE/inference_last.ckpt" 2>/dev/null || true
# MIN_GAIN 0.002 = 2 mm less mean error or half a clip more: below that it is noise. The real gate is measure-run.
improved=$(python -c "import json;s=json.load(open('$SAVE/safe_train.json'));print(int(s['best_score'] is not None and s['start_score'] is not None and s['best_score'] > s['start_score'] + ${MIN_GAIN:-0.002}))")
s3 cp "$SAVE/safe_train.json" "s3://$BUCKET/reports/runs/$RUN_ID/safe_train.json"
if [[ "$improved" != "1" ]]; then
  echo "== NO IMPROVEMENT on the internal evaluation: no measuring, no recording, no PR. Shutting down to save money."
  date -u +%FT%TZ | aws s3 cp - "s3://$BUCKET/reports/runs/$RUN_ID/NO_IMPROVEMENT" --only-show-errors
  exit 0
fi
s3 sync "$SAVE/" "s3://$BUCKET/checkpoints/3b/candidates/$RUN_ID/" --exclude "*epoch_*" --exclude "score_based.ckpt" --exclude "inference_score_based.ckpt"

# For the measurement: which model to compare with (the approved starting point) and how long it trained.
steps=$(python -c "import torch;print(torch.load('$SAVE/last.ckpt',map_location='cpu',weights_only=False)['step_count'])" 2>/dev/null || echo "?")
printf '{"run_id": "%s", "prev": "%s", "train_min": %s, "steps": "%s", "train_set": "%s", "recipe": "%s", "date": "%s"}\n' \
  "$RUN_ID" "$PREV" "$TRAIN_MIN" "$steps" "$TRAIN_SET" "$RECIPE" "$(date -u +%FT%TZ)" > "$ROOT/trained.json"
s3 cp "$ROOT/trained.json" "s3://$BUCKET/reports/runs/$RUN_ID/TRAINED"
echo "== done in $(( ($(date +%s) - t0) / 60 )) min since training started. Shutting down; GitHub Actions measures and records."
