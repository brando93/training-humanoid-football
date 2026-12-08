# training-humanoid-football

A simulated humanoid that learns to move like a person, and then to play football (soccer). Nothing it does is a
recorded animation: every step, jump or kick comes out of the physics, from the torques its "brain" (a neural
network) applies at each joint. If it gets something wrong, it falls.

The end goal is a **football mini-game in Unreal Engine 5** with players that move realistically. The project
advances in stages, without skipping any:

1. **Move like a human, naturally:** stand, walk, turn, jog, run, jump, fall and get up.
2. **Athletic football movement, without the ball:** sprints, 90° cuts, changes of pace and the kicking motion.
3. **The ball:** validated ball physics, then control, dribbling, passing and shooting.
4. **Unreal:** bring the trained players into the game.

**Progress:** 12 of 37 skills mastered (imitated successfully and naturally), all from stages 1 and 2.
Details live in the [skills checklist](docs/skills_checklist.md), which updates itself after every measured run.

## Progress in clips

**Nov 22, 2026: day one.** NVIDIA's pretrained tracker, before any fine-tuning, imitates human motions from the
CMU mocap database in the MuJoCo simulator: a kick, single-leg hops and a 90° running cut.

<img src="docs/media/progreso/01-2026-11-22-imita-cmu.gif" width="360" alt="The humanoid imitates a kick, single-leg hops and a 90-degree cut">

**Nov 22, 2026: first checklist measurement.** Getting up from lying face down, one of the skills it could do from the start.

<img src="docs/media/progreso/02-2026-11-22-levantarse.gif" width="320" alt="The humanoid gets up from the floor">

**Nov 24, 2026: first approved model after GPU training.** Every run is compared side by side with the previous
model (left) before it is approved. A 90° cut while jogging, and single-leg hops:

<img src="docs/media/progreso/03-2026-11-24-corte-90.gif" width="480" alt="90-degree cut while jogging, before and after">
<img src="docs/media/progreso/04-2026-11-24-saltos-un-pie.gif" width="480" alt="Single-leg hops, before and after">

The clips from every run (all skills) are on the [`media`](../../tree/media/runs) branch.

## How it works

```
 daily-train (GitHub Actions, OIDC)          measure-run (GitHub Actions, CPU, $0)        run-pr
 ─────────────────────────────────           ─────────────────────────────────────        ──────
 spot GPU (Isaac Lab) fine-tunes the   ──▶   MuJoCo: 5 tries per clip, side-by-side  ──▶  PR with clips,
 approved model with PPO; rotates            videos, report; or a baseline measure        metrics and the
 recipes; keeps the best checkpoint;         of the approved model when clips change      updated checklist
 auto-rejects anything worse                                                                     │
        ▲                                                                                         │ merge
        └──────────────── promote-run: the merged model becomes the starting point ◀──────────────┘
                          watchdog: daily health report in an issue, alerts when something breaks
```

- **Body and starting point:** NVIDIA's [ProtoMotions](https://github.com/NVlabs/ProtoMotions) with the Anatomical SOMA
  body and its pretrained tracker, which imitates any human motion it is shown.
- **Reference clips:** [CMU Motion Capture](http://mocap.cs.cmu.edu) (free to use), retargeted to the SOMA body with our own retargeter.
- **Training:** PPO fine-tuning on an AWS spot GPU (Isaac Lab), one run a day, under a $50/month spending cap.
  The GPU only trains; measurement and videos run for free in GitHub Actions with MuJoCo.
- **Safety net:** frozen normalization, critic warm-up, early stop if it gets worse, best checkpoint kept.
  A model that loses any skill is rejected automatically.
- **Human review:** each improving run opens a PR with its clips and metrics. A skill counts when the humanoid does it
  (100% success over 5 tries, error < 10 cm) and it looks natural (a visual score). Merging the PR promotes the model.
- **Game (later):** MuJoCo embedded in Unreal for player and ball physics; policies run as ONNX.

Full plan: [docs/plan.md](docs/plan.md) · Experiment log: [journal/experiments.md](journal/experiments.md) ·
Efficiency and market plan: [docs/efficiency_and_market_plan.md](docs/efficiency_and_market_plan.md) ·
Licensing: [docs/licensing.md](docs/licensing.md) · Agent instructions: [CLAUDE.md](CLAUDE.md)

## Getting started (Mac)
```bash
brew install gitleaks
make hooks
make login
make check-account
```

## Security
No long-lived keys: SSO locally, OIDC in GitHub Actions, instance profiles on EC2.
Mocap data and licensed models are never committed (see [docs/licensing.md](docs/licensing.md)).
