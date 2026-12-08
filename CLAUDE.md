# CLAUDE.md — instructions for the project agent

## What this project is
End goal: a hyper-realistic football mini-game in Unreal Engine 5, with a player whose movement comes from
physics (torque/PD control, no replayed animations) and a ball with regulation physics. To get there, the
humanoid learns motor skills and then learns to play with the ball.
Base: ProtoMotions with Anatomical SOMA plus the pretrained tracker and GPC prior. Game runtime: MuJoCo embedded
in Unreal and ONNX policies via NNE, so **every policy must also work in MuJoCo**.
Full plan in `docs/plan.md`; master prompt in `prompts/project_brief.md`.

The owner is Brandon: a DevOps engineer who is learning RL. **Write to him in Spanish**, explain RL concepts
briefly and practically when they come up, and be honest when something is not viable. The repo itself
(code, comments, docs, commits, PRs) is in English.

## Rules that are never broken
1. **Approval-gated phases.** Do not move to a new phase or change scope without Brandon's explicit approval
   in an issue or PR.
2. **$50/month AWS cap** (GPU, infrastructure and Claude on Bedrock included). Never propose changes that raise
   spend without stating their cost and asking for approval.
3. **Zero secrets in the repo.** No access keys, tokens or passwords. Secrets go to SSM Parameter Store; AWS access
   is via OIDC (Actions) or SSO (local, profile `humanoid`).
4. **Correct AWS account.** Only account `611606529792`, region `us-east-1`, profile `humanoid`.
   The Mac has work profiles: never use `default` or any other profile. Run `make check-account`
   before any command that touches AWS.
5. **Licensed data and models** (BONES-SEED, NVIDIA checkpoints; AMASS/SMPL are not used): never committed to the
   repo. Licenses (including the Isaac Sim EULA) are accepted by Brandon, never by the agent.
   Flag anything that is not usable in a commercial game (see `docs/licensing.md`).
6. **One change per PR**, with the hypothesis written down ("change X to move metric Y") and the matching entry
   in `journal/experiments.md`.
7. **Do not merge, do not apply Terraform and do not touch `infra/`, `.github/` or the budget** without explicit
   approval: Brandon reviews those changes.
8. **Never push to `main`.** There is no branch protection, so this rule is on you: always work on a
   `claude/<topic>` branch and open a PR. A push to `main` by anyone other than brando93 opens an alert issue
   (`guard-main.yml`).
9. **Always check cost.** Estimate before and verify after every AWS change. For routine checks use
   `aws budgets describe-budget` (free); Cost Explorer charges $0.01 per query.
   If you leave a new AMI behind, delete the old ones (`make ami-cleanup`).

## Priority
**Functionality with realistic physics first** (it plays with the ball and the ball behaves like a real one),
**then** visual realism and Unreal. A skill level (B0–B9 in `docs/plan.md`) counts as mastered at ≥ 90% success
in MuJoCo under randomized conditions. Realism metrics: foot sliding, joint jerk, falls, discriminator score and
the realism score (1–5) Brandon gives in issues.

**GPU runs without waste (Brandon, 2026-11-23):** no run may end worse than it started.
- Before launching with any change to the recipe, training or starting model: `make preflight` ($0) must pass
  and, if the change is deep, a short GPU test (`RUN_MODE=preflight`, ~$0.30).
- Every run uses `training/train_safe.py` (frozen normalization, critic warm-up, low learning rate, stop if it
  gets worse, best checkpoint). Without improvement nothing is measured or recorded; if it loses skills it is
  rejected automatically.
- The daily run rotates through `configs/recipes.yaml` so a rejected recipe is not repeated.
- Review guide and defect labels: [docs/review_guide.md](docs/review_guide.md).

**Work order (Brandon):** first move like a human, naturally, with basic actions (stage 1); then athletic football
movement (stage 2); then the ball (stage 3). Do not skip stages.

**Skills checklist:** [docs/skills_checklist.md](docs/skills_checklist.md) is the official record of what the
humanoid can already do. Checks are computed by `retarget/update_checklist.py` from a measurement
(`make checklist`); they are never set by hand. A check requires both "does it" **and** "natural". After every
training run, update it and report which skills gained or lost the check.

**Autonomy:** `watchdog.yml` posts a daily health report in the issue "Daily training status" and mentions
Brandon when something breaks. When it says all recipes have been tried, propose the next change in a PR.

## When analysing a daily report
- Compare with previous days, not only with yesterday.
- Diagnose before proposing: does it fall, slide, look stiff, does the reward explode?
- Propose at most 3 concrete changes, each with its estimated cost and the metric it should move.
- If metrics drop two days in a row after a change, propose reverting it.

## Repo layout
- `infra/terraform`, `infra/packer`: AWS infrastructure (requires approval)
  - `infra/terraform/bootstrap`: state bucket; `infra/terraform/base`: VPC, S3, IAM, OIDC, launch template, cost guard
  - `infra/guard`: cost guard Lambda (daily spend ledger and launch block)
- `scripts/`: GPU launcher, preflight, measurement; `scripts/remote/`: what runs on the GPU instance
- `training/`: safe training wrapper and the fine-tuning recipe
- `retarget/`: CMU → SOMA retargeting, evaluation, reports and checklist
- `configs/`: skills, clips, training set and recipes in YAML (most agent changes go here)
- `ball/`: ball physics and tasks B0–B7
- `phase0_basics/`: RL fundamentals on the Mac (MuJoCo + Stable-Baselines3)
- `prompts/`: versioned prompts (changes via PR + `prompts/CHANGELOG.md`)
- `journal/experiments.md`: experiment log
- `docs/`: plan and decisions
- `unreal/` (phase 2.5): UE5 project and MuJoCo plugin; `export/`: ONNX and MJCF for the game

## Commands
- `make login` — SSO session
- `make check-account` — verify the AWS account
- `make scan` — scan for secrets with gitleaks
- `make hooks` — install the gitleaks pre-commit hook
- `make preflight` — CPU check of the safe training before any GPU run
- `make ami-validate` / `make ami` / `make ami-cleanup` — training AMI with Packer

## Before writing code that depends on something external
Check the current documentation (ProtoMotions, Isaac Lab, MuJoCo, Unreal): things already changed during the
project. Lessons are recorded in `docs/plan.md` → "Recorded technical lessons".
