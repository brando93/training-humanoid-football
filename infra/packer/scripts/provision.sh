#!/usr/bin/env bash
# Provisions the training AMI. Runs as root on the build instance (no GPU).
#
# Important: this script does NOT accept the Isaac Sim EULA. Brandon accepts it
# by storing the SSM parameter /humanoid/isaacsim/eula_accepted = "yes"; the startup script
# (/opt/humanoid/env.sh) only exports OMNI_KIT_ACCEPT_EULA if that parameter exists.
set -euo pipefail

: "${ISAACLAB_COMMIT:?falta ISAACLAB_COMMIT}"
: "${PROTOMOTIONS_COMMIT:?falta PROTOMOTIONS_COMMIT}"

ROOT=/opt/humanoid
VENV="$ROOT/venv"
export DEBIAN_FRONTEND=noninteractive

log() { echo "==> $*"; }

log "System packages"
apt-get update -y
apt-get install -y --no-install-recommends \
  git git-lfs ffmpeg jq unzip \
  libgl1 libglu1-mesa libegl1 libxrandr2 libxinerama1 libxcursor1 libxi6 libxt6
git lfs install --system

log "AWS CLI"
if ! command -v aws >/dev/null 2>&1; then
  curl -sSfL -o /tmp/awscliv2.zip https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip
  unzip -q /tmp/awscliv2.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws /tmp/awscliv2.zip
fi

log "uv"
curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin INSTALLER_NO_MODIFY_PATH=1 sh

mkdir -p "$ROOT"
chown ubuntu:ubuntu "$ROOT"

# Everything Python is installed as ubuntu, not root.
sudo -u ubuntu -H env ROOT="$ROOT" VENV="$VENV" \
  ISAACLAB_COMMIT="$ISAACLAB_COMMIT" PROTOMOTIONS_COMMIT="$PROTOMOTIONS_COMMIT" \
  bash -euo pipefail <<'USER_EOF'
log() { echo "==> $*"; }
cd "$ROOT"

log "Isaac Lab @ ${ISAACLAB_COMMIT}"
git clone --filter=blob:none https://github.com/isaac-sim/IsaacLab.git
git -C IsaacLab checkout --quiet "$ISAACLAB_COMMIT"

log "ProtoMotions @ ${PROTOMOTIONS_COMMIT} (without downloading every LFS file)"
GIT_LFS_SKIP_SMUDGE=1 git clone --filter=blob:none https://github.com/NVlabs/ProtoMotions.git
git -C ProtoMotions checkout --quiet "$PROTOMOTIONS_COMMIT"

log "Checkpoints and sample clips: only Anatomical SOMA and SOMA23 (plan B)"
git -C ProtoMotions lfs pull --include="\
data/pretrained_models/motion_tracker/anatomic_soma_bones_fsq/**,\
data/pretrained_models/gpc_prior/anatomic_soma_bones/**,\
data/pretrained_models/motion_tracker/soma_bones_fsq/**,\
data/pretrained_models/gpc_prior/soma_bones/**,\
data/motion_for_trackers/*soma*"

export UV_HTTP_TIMEOUT=600
# The Isaac Lab root is a uv project with `package = false`: `uv pip install -e .` fails
# and `uv sync` does not resolve at this commit (platform clash with pytetwild/teleop).
# The root's dependencies are installed without building it (verified 2026-11-22).
log "Isaac Lab + Isaac Sim (root dependencies, --extra isaacsim)"
uv venv --python 3.12 "$VENV"
(cd IsaacLab && VIRTUAL_ENV="$VENV" uv pip install -r pyproject.toml --extra isaacsim)
# shellcheck disable=SC1091
source "$VENV/bin/activate"
python -c "import torch, isaaclab; print('OK torch', torch.__version__, '| isaaclab', isaaclab.__file__)"

# Make ProtoMotions use exactly the torch/numpy/warp/newton/isaacsim pinned by Isaac Lab.
# These are overrides (not constraints), as in Isaac Lab: they replace isaacsim's pins
# (e.g. numpy==2.3.1) instead of clashing with them.
uv pip freeze | grep -iE '^(torch|torchvision|torchaudio|numpy|pillow|warp-lang|newton|isaacsim)(\[|=| @)' > "$ROOT/constraints.txt" || true
log "Versions pinned for ProtoMotions:"; cat "$ROOT/constraints.txt"

log "ProtoMotions (backend Isaac Lab)"
PM_INDEX=(--extra-index-url https://pypi.nvidia.com --extra-index-url https://download.pytorch.org/whl/cu128 --index-strategy unsafe-best-match)
uv pip install -e "$ROOT/ProtoMotions[isaaclab]" --overrides "$ROOT/constraints.txt" "${PM_INDEX[@]}"
uv pip install -r "$ROOT/ProtoMotions/requirements_isaaclab.txt" --overrides "$ROOT/constraints.txt" "${PM_INDEX[@]}"

log "MuJoCo (validation gate for the game runtime)"
uv pip install "mujoco>=3"

log "Cache cleanup"
uv cache clean
USER_EOF

log "Checks (no GPU)"
# torch cu130 needs an NVIDIA driver from the 580 series or later.
echo "NVIDIA driver installed: $(modinfo -F version nvidia 2>/dev/null || echo unknown)"
sudo -u ubuntu -H bash -euo pipefail <<'CHECK_EOF'
source /opt/humanoid/venv/bin/activate
python - <<'PY'
import importlib, sys
for mod in ("torch", "mujoco", "protomotions"):
    m = importlib.import_module(mod)
    print(f"OK {mod} {getattr(m, '__version__', '')}")
print("python", sys.version.split()[0])
PY
CHECK_EOF

# An undownloaded LFS file is a ~130-byte "pointer" and breaks model loading.
# Only the folders we download on purpose are checked (the G1 models and the continuous SOMA
# tracker stay as pointers and are not used).
DATA="$ROOT/ProtoMotions/data"
NEEDED=(
  "$DATA/pretrained_models/motion_tracker/anatomic_soma_bones_fsq"
  "$DATA/pretrained_models/gpc_prior/anatomic_soma_bones"
  "$DATA/pretrained_models/motion_tracker/soma_bones_fsq"
  "$DATA/pretrained_models/gpc_prior/soma_bones"
)
bad=0
for d in "${NEEDED[@]}"; do
  [[ -f "$d/inference_last.ckpt" ]] || { echo "ERROR: missing $d/inference_last.ckpt"; bad=1; }
  while IFS= read -r -d '' f; do
    if head -c 64 "$f" | grep -q "git-lfs.github.com/spec"; then
      echo "ERROR: undownloaded LFS file: $f"; bad=1
    fi
  done < <(find "$d" -type f -print0)
done
while IFS= read -r -d '' f; do
  if head -c 64 "$f" | grep -q "git-lfs.github.com/spec"; then
    echo "ERROR: undownloaded LFS clip: $f"; bad=1
  fi
done < <(find "$DATA/motion_for_trackers" -name '*soma*' -type f -print0)
[[ $bad -eq 0 ]] || exit 1
for d in "${NEEDED[@]}"; do ls -lh "$d/inference_last.ckpt"; done

log "Runtime environment script"
cat > "$ROOT/env.sh" <<'ENV_EOF'
# Load with: source /opt/humanoid/env.sh
source /opt/humanoid/venv/bin/activate
export PROTOMOTIONS_ROOT=/opt/humanoid/ProtoMotions
export ISAACLAB_ROOT=/opt/humanoid/IsaacLab
# The Isaac Sim EULA only counts as accepted if Brandon stored the parameter.
if [[ "$(aws ssm get-parameter --name /humanoid/isaacsim/eula_accepted --query Parameter.Value --output text 2>/dev/null)" == "yes" ]]; then
  export OMNI_KIT_ACCEPT_EULA=YES
else
  echo "WARNING: the Isaac Sim EULA is not accepted (/humanoid/isaacsim/eula_accepted). Isaac Lab will not start." >&2
fi
ENV_EOF
chmod 644 "$ROOT/env.sh"

log "System cleanup"
apt-get clean
rm -rf /var/lib/apt/lists/* /tmp/*
# Make every new instance generate its own keys and identity.
rm -f /etc/ssh/ssh_host_*
truncate -s 0 /etc/machine-id
du -sh "$ROOT"
log "Done"
