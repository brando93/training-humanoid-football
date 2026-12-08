# Phase 0 — RL fundamentals (on the Mac, $0)

Goal: understand hands-on what an observation, an action and a reward are, and how PPO learns,
before touching ProtoMotions. Uses the Gymnasium humanoid (MuJoCo), which runs on CPU.

## Single local environment
One environment (Python 3.12, a single torch) for Phase 0 **and** for testing ProtoMotions in MuJoCo.

1. Clone ProtoMotions (once, ~120 MB with the anatomical tracker; `third_party/` is in `.gitignore`):
   ```bash
   cd ~/Projects/training-humanoid-football && mkdir -p third_party && cd third_party
   GIT_LFS_SKIP_SMUDGE=1 git clone --filter=blob:none https://github.com/NVlabs/ProtoMotions.git
   cd ProtoMotions && git checkout 13de0cccd06f53ce5c9cf9ec7d1932c7da73610f
   git lfs pull --include="data/pretrained_models/motion_tracker/anatomic_soma_bones_fsq/**,data/motion_for_trackers/anatomic_soma_bones_seed_mini.pt"
   ```
2. Install the environment (~300 MB; ~2–5 min depending on the network):
   ```bash
   make local-env
   ```
3. Use it without activating anything: `uv run python ...` inside `phase0_basics/`. Or activate it:
   `source phase0_basics/.venv/bin/activate` (leave with `deactivate`). In VS Code: *Python: Select Interpreter* →
   `phase0_basics/.venv/bin/python`.

Measured on the M3 Pro (2026-11-22): simulation ~6,500 steps/s per environment; PPO training ~4,900 steps/s with 8 environments.

## MuJoCo gate: Anatomical SOMA on the Mac
```bash
make soma-mujoco-eval
```
Evaluates the pretrained tracker on 10 sample clips with MuJoCo physics on CPU (the physics that will run in Unreal).
Result on 2026-11-22: **10/10 clips without falls** (`success_rate` 1.0), mean body position error 4.5 cm,
mean rotation error 0.19 rad (~11°), 7.7% of frames with high jerk.

## Exercises

| # | Command | What to watch | Success |
|---|---|---|---|
| 1. Stand | `uv run python train.py --task stand --steps 300000` | Episode length rises to ~1000 steps | Upright for 15 s without falling, drift < 0.5 m |
| 2. Walk | `uv run python train.py --task walk --steps 1000000` | Mean reward and distance grow | Walks ≥ 10 s without falling |
| 3. Cheat | `uv run python train.py --task hack --steps 300000` | High reward… but watch the video | See how the reward gets exploited without walking |

After each one:
```bash
uv run python evaluate.py --task stand
```
Monitor while it trains (another terminal):
```bash
uv run tensorboard --logdir runs
```
Open http://localhost:6006 → `rollout/ep_len_mean` (how long it lasts) and `rollout/ep_rew_mean` (reward).

Measured time on the M3 Pro: ~1 min per 300k steps with 8 environments (~4,900 steps/s).

## Concepts (short version)
- **Observation** (348 numbers in Humanoid-v5): joint positions and velocities, contact forces.
  It is everything the agent "knows" about the world.
- **Action** (17 numbers between -0.4 and 0.4): the torque of each motor, 67 times per second.
- **Reward**: one number per step. The agent maximizes the sum. It optimizes exactly what you wrote:
  if the reward has a loophole, it finds it (exercise 3).
- **Episode**: one attempt, until it falls or reaches 1000 steps.
- **PPO**: tries actions, measures how well they went (advantage) and nudges the network toward what
  worked, without straying too far from the previous version (the "clip"). That is why it is stable.
- **VecNormalize**: normalizes observations and rewards; without it, humanoids learn much worse.

## Troubleshooting common problems
| Symptom | Likely cause | What to try |
|---|---|---|
| `ep_len_mean` does not rise | The alive bonus doesn't outweigh the penalties | Lower penalties or raise the alive bonus |
| Shakes or vibrates | Energy penalty too low | Raise the `effort` weight |
| Crawls or dives | Hackable reward (exercise 3) | Require a high torso and end the episode on a fall |
| Learns, then gets worse | High `learning_rate` | Lower it to 1e-4 |
