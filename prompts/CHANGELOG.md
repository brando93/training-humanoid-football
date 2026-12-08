# Prompt changelog

Every change to a prompt is recorded here: what changed, why and what evidence supports it.

## 2026-12-07 (v4.2)
- The whole repository (code, docs, prompts, configs) is now in English. Brandon is still addressed in Spanish.

## 2026-11-22 (v4.1)
- Brandon: before the ball, the humanoid must master a football player's basic skills. Phase 3
  (body: can do it, does it on command, robustness) comes before Phase F (ball physics).

## 2026-11-22 (v4)
- `project_brief.md` v4: Brandon's priority → first functionality with the ball and realistic physics,
  then visual realism and Unreal. New Phase F (ball physics) before ball skills;
  Unreal moves to Phase 6. Functional metrics per level (B0–B9) instead of "100%".
- Evidence: the pretrained tracker already works in MuJoCo (10/10 clips), so the bottleneck
  is the ball, not the body.

## 2026-11-22 (v3.1)
- `project_brief.md` v3.1: real spot prices (g6.2xlarge ~$0.75/h, not ~$0.45) and the g4dn.2xlarge option;
  rule to always check cost; verify current documentation of external tools;
  Brandon accepts licenses; "Current status" section pointing to `docs/plan.md`.
- `CLAUDE.md`: cost and license rules, updated data (BONES-SEED instead of AMASS), AMI commands.
- Evidence: spot price measurement of 2026-11-22 and the AMI build failures (see `docs/plan.md`).

## 2026-11-22 (v3)
- `project_brief.md` v3: the end goal becomes a hyper-realistic mini-game in Unreal Engine 5.
  The base moves from SMPL/MaskedMimic (checkpoint no longer published, non-commercial license) to Anatomical SOMA
  + GPC prior. Runtime: MuJoCo embedded in Unreal, ONNX policies via NNE, validation gate in
  MuJoCo. New phases 2.5 (Unreal runtime spike) and 7–8 (vertical slice and packaging).
- `docs/plan.md` v3 with the game architecture and the "feels like a game" metrics.

## 2026-11-22
- `project_brief.md` v2: master prompt based on ProtoMotions, a ladder of motor and
  ball skills, autonomous AWS infrastructure with a $50 cap and a review loop with Claude.
- `CLAUDE.md` v1: agent rules (phases with approval, budget, zero secrets, correct AWS account).
