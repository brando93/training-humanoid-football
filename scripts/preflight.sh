#!/usr/bin/env bash
# Pre-flight check ($0, ~3 min on the Mac). Required before launching a GPU run if the recipe,
# the training code or the starting model changed. Verifies:
#  1. what the starting checkpoint contains (actor, critic, normalization);
#  2. that safe training starts, freezes, evaluates, stops and keeps the best model (MuJoCo, CPU);
#  3. that the policy does NOT deform in the first steps (small KL) and that normalization does not move.
# Usage: make preflight   (CHECKPOINT=... for another starting model)
set -euo pipefail
REPO="$(cd "$(dirname "$0")/.." && pwd)"
PM="$REPO/third_party/ProtoMotions"
PY="$REPO/phase0_basics/.venv/bin/python"
CKPT="${CHECKPOINT:-data/pretrained_models/motion_tracker/anatomic_soma_bones_fsq/inference_last.ckpt}"
OUT="$PM/results/preflight"
cd "$PM"

echo "== 1. Starting checkpoint: $CKPT"
"$PY" - "$CKPT" <<'PYEOF'
import sys, torch
m = torch.load(sys.argv[1], map_location="cpu", weights_only=False)
sd = m["model"]
actor = [k for k in sd if k.startswith("_actor")]
critic = [k for k in sd if k.startswith("_critic")]
norm = [k for k in sd if "running_obs_norm" in k]
print(f"   actor: {len(actor)} tensors | critic: {len(critic)} | normalization: {len(norm)} | "
      f"optimizers: {'yes' if any('optimizer' in k for k in m) else 'no'} | previous steps: {m.get('step_count')}")
if not actor:
    sys.exit("   ERROR: no actor")
if not critic:
    print("   WARNING: no critic -> critic warm-up is required (WARMUP_EPOCHS > 0)")
PYEOF

echo "== 2. Safe training in MuJoCo (CPU, ~2 min)"
rm -rf "$OUT"
LOCAL_SMOKE=1 FORCE_CPU=1 FT_EVAL_EVERY=3 WARMUP_EPOCHS=2 TRAIN_MIN=2 \
  "$PY" "$REPO/training/train_safe.py" --robot-name anatomic_soma --simulator mujoco \
  --experiment-path "$REPO/training/fase3b_finetune.py" --motion-file "$REPO/data/cmu_motions/frenar_en_seco.pt" \
  --num-envs 1 --batch-size 32 --experiment-name preflight --headless --checkpoint "$CKPT" > "$OUT.log" 2>&1 \
  || { tail -20 "$OUT.log"; echo "ERROR: safe training failed (log: $OUT.log)"; exit 1; }
grep -a "\[train_safe\]" "$OUT.log" | sed 's/^/   /'

echo "== 3. Checks"
"$PY" - "$CKPT" "$OUT" <<'PYEOF'
import glob, json, sys, torch
from tensorboard.backend.event_processing.event_accumulator import EventAccumulator
ckpt, out = sys.argv[1], sys.argv[2]
st = json.load(open(f"{out}/safe_train.json"))
ok = True
def check(cond, msg):
    global ok
    print(f"   {'OK  ' if cond else 'FAIL'} {msg}")
    ok &= bool(cond)
check(st["start_score"] is not None and len(st["evals"]) >= 2, f"evaluated {len(st['evals'])} times (start {st['start_score']})")
check(st.get("frozen_normalizers", 0) > 0, f"normalization frozen in {st.get('frozen_normalizers', 0)} modules")
check(st["best_score"] is not None and st["best_score"] >= st["start_score"], f"best score {st['best_score']} >= start")
ea = EventAccumulator(glob.glob(f"{out}/lightning_logs/*/events*")[0]); ea.Reload()
kl = max(x.value for x in ea.Scalars("actor/approx_kl"))
check(kl < 0.05, f"max actor KL {kl:.2e} < 0.05 (the failed run had 0.99)")
a = torch.load(ckpt, map_location="cpu", weights_only=False)["model"]
b = torch.load(f"{out}/score_based.ckpt", map_location="cpu", weights_only=False)["model"]
drift = max((a[k].float() - b[k].float()).abs().max().item() for k in a if "running_obs_norm" in k and a[k].dtype.is_floating_point)
check(drift == 0, f"normalization did not move (change {drift:.1e})")
if not ok:
    sys.exit("PRE-FLIGHT FAILED: do not launch on GPU")
print("   Pre-flight OK: safe to launch on GPU.")
PYEOF
