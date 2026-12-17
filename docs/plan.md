# Project plan — v5 (2026-12-17): realistic movement in Unreal Engine

**Decision (Brandon, 2026-12-17):** build the player in **Unreal Engine 5** on top of what Unreal and its
packs already provide, and spend all effort on **movement physics**: make the humanoid move like a real
football player (and a real person in basic activities) as realistically as possible. Ball touches come next,
if possible. **Out of scope for now:** game AI, teams, matches, menus, visuals beyond the body.

Why the change: after a month of physics-based tracking (v4 below), the approved model fails all 5 endurance
tests (`docs/endurance.md`) and looks unnatural. Unreal's Game Animation Sample already runs, stops, turns and
jumps with commercial quality from 500+ motion-capture animations with motion matching. Commercial football
games use captured animation plus physics layers, not a fully learned body. So we start from that base and
add physical realism on top, measured at each step.

### Stack
- **UE 5.8** on Brandon's Mac (Apple Silicon), with the **Game Animation Sample** (free, Fab) as the base:
  motion matching, stride/orientation warping, foot placement.
- **Football animation packs** from Fab added to the motion-matching database (purchases are Brandon's decision).
- **Physics layer:** Unreal's Physics Control / Physical Animation components drive a simulated body that
  follows the animation (an "active ragdoll"), so weight, inertia, pushes and stumbles are physical. This is the
  same idea as our tracker, but it starts from animation that already looks right.
- Later, **own motion captures** (phone-based markerless capture of real people, recorded by us) to fill gaps.

### Milestones (one at a time, Brandon approves each)
| # | Milestone | What Brandon sees | Done when |
|---|---|---|---|
| U0 | Base running in Unreal | UE 5.8 + Game Animation Sample on the Mac: walk, jog, sprint, stop, turn, jump with a gamepad | Brandon has played it; baseline video and numbers recorded |
| U1 | Realism measurements | Automatic report per change: foot sliding (cm), jerk, input response time, falls, stride vs real mocap | Report runs headless on the Mac with one command |
| U2 | Football locomotion | Football posture jog, sprint, hard brake, 45/90/180° cuts, backpedal, side-steps, two-foot jump, header jump | Each move chains from any other; metrics within targets |
| U3 | Physical body | Weight shifts, inertia on stops and cuts, shoves cause a stumble and recovery, real falls only from big hits | Never falls by itself; recovers from moderate shoves (endurance tests ported) |
| U4 | Ball (if possible) | Physical ball; foot reaches it exactly: touches, dribble, pass, shot | Ball ladder B0–B5 below |
| U5 | Own captures | Moves missing from the packs, captured by us | Each new capture improves a measured metric |

### Process (kept from v4)
One change per PR with a journal entry, automatic measurement before and after, Brandon judges each version by eye.
Unreal assets (Epic, Fab) cannot be redistributed, so the Unreal project lives in a **new private repo**.
Some steps happen in the Unreal editor and are done by Brandon following written instructions; scripting,
C++ and measurement are done by Claude.

### What is paused
The physics-tracking pipeline (v4): `daily-train` is disabled since 2026-12-17, so no more GPU spend.
Everything else (models in S3, measurements, endurance tests) is kept as reference; the endurance tests are the
model for the U3 checks.

---

# Previous plan — v4 (paused 2026-12-17)


**Priority (decided by Brandon on 2026-11-22):**
1. **Functionality:** a humanoid that can play with the ball (dribble, control, pass, shoot)
   with **ball and body physics as realistic as possible**.
2. **Then** visual realism and the export to Unreal Engine 5 for the mini-game.

Until then, the visual realism of the motion is not polished: it is enough for the motion to be physical and functional.

**End goal:** a football mini-game in **Unreal Engine 5**, with a player whose movement comes from physics
(no replayed animations) and a ball with regulation physics. One player, one ball, a small pitch, gamepad control.

General rule: no move to the next phase or stage without Brandon's approval.

## Roadmap: step by step (updated 2026-12-17)
One milestone at a time; each one is checked in MuJoCo (the game's physics) before the next starts.
Estimates are ranges, recalibrated with real runs; reinforcement learning is unpredictable.

| # | Milestone | What Brandon sees | How we know it is done | Estimate | Status |
|---|---|---|---|---|---|
| M1 | Body imitates human motion | GIFs in each run PR: the humanoid replays mocap clips with physics | Skills checklist, stages 1–2 (100% success, < 10 cm, natural ≥ 4/5) | Ongoing | 🟡 12 of 47 skills checked; improves with every run |
| M2 | **Interactive demo on the Mac** | Open the simulator, press a key (walk, run, jump, kick…) and the humanoid does it live, chaining actions | Each key works from the current pose; failed transitions are listed | 1–2 weeks | ▶️ Started 2026-12-17 |
| M3 | Real control: speed and direction | Drive it like a game with keyboard or gamepad: direction, speed, stop, turn, jump | Phase 3b: each command within tolerance in 90% of episodes | 4–8 weeks after M2 | |
| M4 | Robust | Any command at any time, smooth transitions, withstands pushes | Phase 3c: no falls under moderate pushes, gets up in < 3 s | ~3–4 months from now | |
| M5 | The ball | Calibrated ball (Phase F), then B0–B9: touch, control, dribble, pass, shoot | Ball ladder metrics in MuJoCo | After M4 | |
| M6 | Unreal | The same player and ball inside UE5, controlled live | Phase 6: ≥ 60 fps | After M5 | |
| M7 | 1 vs 1 and physical contact | Two players; shielding and arm duels (scaling roadmap below) | Stage 4 of the checklist | After M6 | |

Motion data: public CMU mocap retargeted to the body (http://mocap.cs.cmu.edu). Later, if needed: own recordings,
amateur footage with written consent, Creative Commons videos, licensed datasets. Ball skills are learned mostly
from task rewards with the clips as a style prior, so they do not need a football clip per action.

## Daily automation (what runs without anyone)
Each step starts the next one directly; the crons are only a fallback. Brandon only merges or closes run PRs.

| Step | What happens | Workflow / where |
|---|---|---|
| 1. Launch | If allowed (≤ 2 runs per UTC day, no run PR waiting, cost guard OK), a spot GPU trains 45 min with the next untried recipe from the approved model | `daily-train.yml` → AWS (`train-3b.sh`) |
| 2. Wait | Polls S3 every 2 min; when training ends, starts the measurement (red + email if nothing in 150 min) | `daily-train.yml`, job `await-trained` |
| 3. Measure | MuJoCo measurement ×5 per clip, GIFs per skill | `measure-run.yml` (GitHub Actions, $0) |
| 4. Report | Opens the run PR; if it loses a skill the approved model had, closes it and starts step 1 again | `run-pr.yml` |
| 5. Review | Claude looks at every clip and posts a verdict (MERGE / CLOSE) with naturalness scores | Scheduled task `humanoid-run-review` (09:07, 17:07, 21:07 local) |
| 6. Decide | Brandon merges (model promoted, next run starts) or closes (next run starts from the approved model) | GitHub app; `promote-run.yml`, `run-pr-closed.yml` |
| 7. Health | Daily report and alerts | `watchdog.yml`; cost guard Lambda every 10 min |

Safety in every step: one GPU at a time, forced shutdown at 90 min, $3/day and $45/month guard, best checkpoint
kept, automatic reject on regressions. Expected pace: up to 2 runs per day (~$42/month).

## "Can play with the ball", measurable
"100%" is not a metric: it is defined by levels with thresholds. A level counts as mastered when it meets its
metric in ≥ 90% of episodes **in MuJoCo** (the game's physics) with a ball and randomized conditions
(mass, pressure, grass, starting position).

| Level | Skill | Mastery metric |
|---|---|---|
| B0 | Move around the ball | Without stepping on it or tripping |
| B1 | Touch with the right part of the foot | Inside / instep / sole as requested |
| B2 | Step on and control | Ball under control for 3 s, no fall |
| B3 | Stop an incoming ball (first touch) | Ends < 1 m from the foot |
| B4 | Push with short touches | Direction < 15° |
| B5 | Kick a still ball, variable direction and power | Direction < 10°, speed ±15% |
| B6 | Dribble walking and jogging | 20 m without losing it, with direction changes |
| B7 | Receive and pass | Pass < 1 m from the target |
| B8 | Shot on goal | Inside the goal at the requested power |
| B9 | Sequence: dribble → control → shoot | Full play without intervention |

## "Hyper-realistic" ball physics (Phase F, on the Mac)
What most engines do not provide and must be modelled explicitly, identically in training and in the game:
- Mass 0.41–0.45 kg, circumference 68–70 cm (regulation), pressure → bounce (measured coefficient of restitution).
- **Rolling resistance** on grass (without it the ball rolls almost forever).
- **Aerodynamic drag** (including the "drag crisis" at high speed) and the **Magnus effect** (spin).
- Foot-ball contact: calibrated friction and contact stiffness (direction and spin of the ball when struck).
- Every property has an automatic test against published reference values (drop, roll, shot with and without spin).
- Isaac Lab (PhysX) has no aerodynamics: drag and Magnus forces are applied as external forces with the same code
  in both simulators, so the ball behaves the same in training and in play.

## Game architecture (design decision)

```
Gamepad → Game controller (UE C++)
            │  "run over there at 6 m/s", "pass to point X with power Y"
            ▼
       Task policy (ONNX, via Unreal NNE)               ← trained with RL on AWS
            ▼
       Tracker / motion prior (ONNX)                    ← pretrained (Anatomical SOMA + GPC)
            ▼  PD targets for every joint, 30–60 Hz
       MuJoCo embedded in Unreal (our C++ plugin)       ← humanoid + ball + pitch
            ▼  pose of every body, every frame
       Skeletal mesh (MetaHuman/footballer) retargeted  ← Unreal only renders
            ▼
       Lumen, camera, sound, UI
```

- **Player and ball physics run in MuJoCo, not Chaos.** A policy trained in one engine fails in another
  (sim-to-sim gap); using MuJoCo in the game and in validation avoids it. MuJoCo is Apache-2.0 and an easy-to-embed
  C library. There is no official Unreal plugin: we write it (thin C++: load the MJCF, `mj_step`, read poses).
- **Unreal handles the visuals:** a high-quality mesh retargeted to the simulated skeleton, lighting, camera,
  stadium, sound. The rest of the world (goals, net, crowd) can use Chaos as long as it does not touch the player or the ball.
- **Policy inference in Unreal with NNE (ONNX).** One character at 30–60 Hz fits on the CPU.
- **Simulated body: Anatomical SOMA** (tracker *"verified in MuJoCo"* by ProtoMotions). Plan B: SOMA23.

## Training and validation
- **Pretrained prior and tracker** from ProtoMotions (Isaac Lab), adapted with GPC (PEFT: prior → SFT → RLFT with PPO).
- **Task training** in Isaac Lab on AWS (spot GPU). Option to evaluate in Phase 2: ProtoMotions' Newton backend,
  whose physics is closer to MuJoCo, to shrink the gap with the game.
- **MuJoCo gate:** no policy is accepted until it passes the same test battery in MuJoCo (what will run in Unreal).
  Automated in the daily report.
- **Identical ball on both sides:** same parameters and same calibration tests (drop, roll, strike).

## Phases

| Phase | Content | Success | Where | Status |
|---|---|---|---|---|
| 0. Fundamentals | MuJoCo + Gymnasium + SB3 (optional, for learning only) | — | Mac | Optional, paused |
| 1. Infrastructure | Stages I1–I13 (below) | Autonomous daily run with a report | AWS | I1–I4 ✅, I7 partial (cost guard) |
| 2. Pretrained model | Anatomical SOMA tracker in MuJoCo | Follows clips without falling | Mac | ✅ 10/10 clips |
| **3a. Can the body do it?** | Battery of basic footballer skills (below): the tracker imitates clips of each skill in MuJoCo | ≥ 90% of each skill's clips without falls, position error < 10 cm | Mac, $0 | ✅ It can do all of them; reliability < 90% in fast running, one leg and getting up (see `docs/reports/battery_3a.md`) |
| **3b. Do it on command** | Interactive demo on the Mac (M2), then command interface: speed and direction (steering with the GPC prior), stop, turn, jump, kick in the air (M3) | Meets each command within tolerance (below) in 90% of episodes | Mac ($0), then AWS (GPU) | In progress: tracker fine-tuning on CMU clips; M2 demo started 2026-12-17 |
| **3c. Robustness** | Pushes, transitions between skills, getting up | No falls under moderate pushes; gets up in < 3 s | AWS + Mac gate | |
| F. Ball physics | Calibrated ball and pitch (bounce, roll, drag, Magnus, foot-ball contact) | Physics tests within tolerance | Mac, $0 | After Phase 3 |
| 4. Ball B0–B5 | Move nearby, touch, step on, stop, push, kick | Per-level metric in MuJoCo | AWS + Mac gate | |
| 5. Ball B6–B9 | Dribble, pass, shoot, full play | Per-level metric in MuJoCo | AWS + Mac gate | |
| 6. Unreal runtime | MuJoCo plugin in UE5, ONNX policies via NNE | Player + ball controlled live at ≥ 60 fps | Mac | |
| 7. Realism and vertical slice | Own clips, style polish, MetaHuman, pitch, gamepad | Playable 2-minute match | Mac + AWS | |
| 8. Polish and packaging | Performance, build, trailer | Build on another machine | Mac | |
| 9. Future | Commercial licenses, more players (see the scaling roadmap below), goalkeeper | Separate project | — | |

### Scaling roadmap: from one player to a team (Brandon, 2026-12-16)
Start small and grow one step at a time. Each step must be mastered, measured in MuJoCo, before the next one.

| Step | Content | Key idea |
|---|---|---|
| 1. One player | The phases above, up to a playable player with the ball | Where we are now |
| 2. 1 vs 1 | Duplicate the same trained player as the opponent | No new model: both players run the same policy and each sees the other as part of the game |
| 3. Physical contact | Train real collisions: duels for the ball, shoulder pushes, falls from contact | Contacts come from physics, not animations; this is the realism edge over current games |
| 4. 2 vs 2 | Add a teammate on each side | Passing and positioning between teammates |
| 5. And so on | Grow the team size step by step | Real-time cost per player is measured at each step |

The perception recipe noted in `docs/efficiency_and_market_plan.md` (SuperVisualMimic: a student that sees the ball
and the opponent on top of the same motor decoder) is the expected way to add opponents without retraining motion.

### Basic footballer skills (Phase 3)

Current status, with checks computed from measurements: [skills checklist](skills_checklist.md).
Order (Brandon, 2026-11-22): **stage 1** move like a human, naturally, with basic actions →
**stage 2** athletic football movement (no ball) → **stage 3** the ball. A check requires "does it" **and** "natural".

#### Naturalness (check criterion, evaluator under construction)
Measured in MuJoCo on the simulation, compared with the real human in the same clip:
| Metric | What it catches | Bar |
|---|---|---|
| Foot sliding during contact (cm/s) | Unrealistic sliding | Close to the real human |
| Smoothness (normalized jerk, sim vs. reference) | Shaking or robotic motion | ≤ reference + margin |
| Joint torques (% of time at the motor limit) | "Brute force" motion | Rarely saturated |
| Ground reaction force (× body weight) | Unrealistic steps and landings | Human ranges (walking ~1.2×, running ~2–3×) |
| Brandon's visual score (1–5) on video | What the metrics miss | ≥ 4 |

Finding 2026-11-22: jerk alone is not enough. The reference clips already have ~20% of windows with high jerk
(up to 67% when running, from mocap and retargeting noise), and the simulation shows less jerk when it fails early.
So naturalness combines several metrics (`retarget/reference_jerk.py` gives the jerk reference).
Priority order for football. **Already tested in MuJoCo (2026-11-22, sample clips, 10/10):** walking,
jogging with a 180° turn, jogging backwards and stopping, vertical jump, lateral jump, falling and getting up,
crouching, turning in place.

| Group | Skills | Command (3b) and tolerance |
|---|---|---|
| Posture | Stable standing, athletic stance (knees bent) | Hold 30 s without falling |
| Locomotion | Walk, jog, run, **sprint** | Requested speed ±10% |
| Changes of pace | Start, **accelerate**, **stop dead** | 0 → 5 m/s in < 2 s; stop from 5 m/s within 1.5 m |
| Changes of direction | Turn in place, turn while running, **45°/90° cuts**, about-turn | Requested heading ±10° |
| Displacements | Lateral shuffle, backpedal, crossover steps | Speed and direction ±15% |
| Balance | One leg, **leg swing** (kick in the air), recover from a push | No fall |
| Jump | Vertical (header), running jump, stable landing | Lands without falling in 95% |
| Ground | Fall safely and **get up** | Standing in < 3 s |

### Motor skills (original list, for reference)
- Posture: standing, recovering balance after pushes.
- Limbs: target poses, flex/extend, at different speeds.
- Dynamic balance: shifting weight, one leg, lifting the foot to different heights and speeds.
- Full body: squat, vertical and forward hop, stable landing.
- Locomotion: walk/run at various speeds, sideways, backwards, stop, turn at different speeds.
- Robustness: getting up after falling, smooth transitions, uneven terrain.
- Pre-football: kick in the air on one leg, sharp direction changes, stop and start, footballer stance.

### Ball ladder (phases 4–5)
See the table "Can play with the ball, measurable" (B0–B9) and Phase F for ball physics.

### "Feels like a game" metrics
- Control latency: from button to first visible change < 100 ms.
- Responsiveness: time from 0 to sprint, turning radius at speed, stopping time.
- Playable robustness: falls per minute of play ≈ 0, except for justified contact or trips.
- Performance: physics + 2 ONNX inferences < 4 ms per frame on the M3 Pro Mac.

## Licensing (details in `docs/licensing.md`)
- Code: ProtoMotions, MuJoCo, SOMA-X → Apache-2.0. Unreal Engine: free up to US$1M revenue, then 5%.
- NVIDIA checkpoints → NVIDIA Open Model License (seems to allow commercial use with notice and guardrails; **verify the full text**).
- BONES-SEED → its own license, commercial use **not confirmed** (Bones sells commercial licenses).
- Own mocap (GVHMR) → ours. It is the safe route for a commercial game.
- Prototype and portfolio: everything is fine. Before selling anything: a commercial Bones license or retraining on our own mocap.

## Infrastructure stages

| Stage | Content | Status |
|---|---|---|
| I1 | Account and security: SSO, Budgets, CloudTrail, GPU quotas, SES | ✅ (quotas and SES pending third parties) |
| I2 | GitHub: repo, gitleaks, push-to-main alert, OIDC | ✅ |
| I3 | Base Terraform: VPC without NAT, S3, IAM (launch template moved to I4) | ✅ |
| I4 | Packer AMI (NVIDIA driver, pinned Isaac Lab, ProtoMotions, MuJoCo) + launch template | ✅ AMI `ami-04f81edc1c266cea8` (106.6 GB snapshot ≈ $5.33/month); launch template `humanoid-trainer` (one-time spot, terminate on shutdown, forced shutdown at 90 min, encrypted disk deleted on termination); `scripts/launch-trainer.sh` tries zones by price. L4 test: ~5,500 steps/s with 2048 envs |
| I5 | Daily job: launcher, scheduler, ledger, hard timeout | ✅ `daily-train.yml` (up to 2 runs per UTC day, chained, hourly fallback; skipped while a review is pending) + `train-3b.sh` + `launch-trainer.sh --run`; ledger in the cost guard |
| I6 | Report: clips, comparison, cost; includes the MuJoCo gate | ✅ as a PR: `make_run_report.py` (GIF per skill on the `media` branch, checklist, comparison with the approved model, cost); MuJoCo measurement ×5 in GitHub Actions (`measure-run.yml`). No SES for now (the PR notifies) |
| I7 | Guardrails: Budget Action, sweeper, overspend test | Cost guard ✅ `humanoid-cost-guard` (Lambda every 10 min: run > 100 min, GPU/day > $3 or bill ≥ $45 → terminates the GPU and blocks the launcher); tested by terminating a real instance. Missing: email alert when it trips |
| I8 | Trial week and cost reconciliation | |
| I9 | Daily GitHub issue | ✅ replaced by one PR per run (`run-pr.yml`): review with a 1–5 naturalness score (`apply-review.yml`) and merge = approved model (`promote-run.yml`); daily health report in an issue (`watchdog.yml`) |
| I10 | Claude analyst (Bedrock + OIDC) | |
| I11 | Claude executor (`@claude` → PR) | |
| I12 | Weekly manager and prompt evals | |
| I13 | Local Claude Code with Bedrock + SSO | |

## Repo layout (with Unreal)
- `unreal/` — UE5 project (added in Phase 2.5). Heavy binary assets go to Git LFS or outside the repo.
- `unreal/Plugins/MuJoCoRuntime/` — C++ plugin: embedded MuJoCo + NNE bridge.
- `export/` — export policies to ONNX and the player and pitch MJCF for Unreal.

## External dependencies
- G-family GPU quotas (8 vCPU on-demand and spot): granted.
- SES email verification (click in the AWS email).
- Brandon's acceptance of the Isaac Sim EULA (`docs/licensing.md`).
- Review of the NVIDIA Open Model License and the BONES-SEED license before any commercial use.

## Recorded technical lessons
- OIDC: the repo uses GitHub's immutable subjects (`repo:brando93@45773752/training-humanoid-football@1467320856:...`);
  every new role must trust that prefix.
- Isaac Lab at the pinned commit: the root is a uv project with `package = false`. `uv pip install -e .` fails
  and `uv sync` does not resolve (clash with the `teleop` extra). Install with `uv pip install -r pyproject.toml --extra isaacsim`.
- ProtoMotions clashes with Isaac Sim's pins (e.g. `numpy==2.3.1`): install with `--overrides` of the versions
  Isaac Lab left, as Isaac Lab itself does.
- MuJoCo gate on the Mac (2026-11-22): Anatomical SOMA tracker 10/10 clips without falls, mean error 4.5 cm (`make soma-mujoco-eval`).
- Local environment: a single one (Python 3.12) for Phase 0 and ProtoMotions with MuJoCo; heavy downloads one at a time and visible.
- torch stays on CUDA 13 (`cu130`): needs NVIDIA driver 580 or later (the AMI ships 620.70.06).
- The first AMI snapshot (~107 GB) took ~40 min: Packer needs `aws_polling` with more attempts.
- The snapshot is full (not incremental) because it starts from an AWS AMI: every AMI we keep costs ~$5/month.
- Startup on a fresh GPU disk is dominated by EBS lazy loading (~5.5 min of Python imports): reading the startup
  files in parallel cut it to ~3 min (`docs/efficiency_and_market_plan.md`, E7).

## Decision: no branch protection (2026-11-22, updated 2026-11-24)
GitHub Free offers no branch protection on private repos, and the repo started private. On 2026-11-24 it became
public (unlimited Actions minutes), which enabled secret scanning and push protection. Compensating controls:
- gitleaks in a local pre-commit hook and in CI over the whole history.
- `guard-main.yml`: opens an issue if anyone other than brando93 pushes to `main`.
- In I11, Claude's workflow only works on `claude/*` branches, with `@claude` limited to brando93.

## Budget ($50/month cap)

| Item | Monthly cost |
|---|---|
| Spot GPU | ~$29 |
| Infrastructure (AMI snapshot ~$5.33 measured, S3, temporary disk and IP) | ~$8 |
| Claude on Bedrock | ~$6–8 |
| Margin | ~$5 |

**Measured spot prices in us-east-1 (2026-11-22, 24 h median; updated in `docs/efficiency_and_market_plan.md`):**

| Instance | GPU | RAM | $/h | Hours for $29 |
|---|---|---|---|---|
| g6.2xlarge | L4 24 GB | 32 GB | ~0.75 | ~39 h/month (~1.3 h/day) |
| g4dn.2xlarge | T4 16 GB | 32 GB | ~0.26 | ~110 h/month (~3.7 h/day) |
| g6.xlarge | L4 24 GB | 16 GB | ~0.60 | Same speed as g6.2xlarge (measured 2026-11-25); now tried first |

Cost rules: estimate before and verify after every AWS change; for routine checks use the Budgets API (free),
not Cost Explorer ($0.01 per query). Everything Unreal runs on the Mac: $0.

## Schedule
No fixed training hour: runs start as soon as the previous step finishes (see "Daily automation" above), up to 2 per
UTC day. Fallback crons: `daily-train` hourly at :07, `measure-run` hourly at :17, `run-pr` at 19:37 and 23:37 UTC,
watchdog at 23:47 UTC. Claude's review at 09:07, 17:07 and 21:07 Costa Rica time.
