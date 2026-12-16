"""SAFE training: wraps protomotions/train_agent.py and adds, without modifying ProtoMotions:

0. Frozen normalization: the statistics the model uses to normalize what it sees (learned on NVIDIA's data)
   are not updated with our few clips; if they drift, the model "sees differently" even though its
   weights did not change. This is what NVIDIA's PEFT fine-tuning does too (FREEZE_NORM=1 by default).
1. Critic warm-up: the actor stays frozen (learning rate 0) for the first WARMUP_EPOCHS epochs, so the
   critic learns to judge before the policy is touched.
2. Stop on regression: if the internal evaluation drops more than MARGIN below the starting point for
   PATIENCE evaluations in a row, training stops (last.ckpt remains, but the candidate is the BEST: score_based).
3. Time limit counted from the first epoch (not from Isaac Sim startup): TRAIN_MIN.
4. State in <save_dir>/safe_train.json: starting score, each evaluation, best score and stop reason.
6. Anchor to the approved model (ANCHOR_COEF > 0, off by default): a frozen copy of the starting actor is kept and
   every PPO step adds ANCHOR_COEF * KL(starting policy || current policy) on the same observations. The new policy
   can still learn, but pays for drifting on what it already did well; that is what makes runs forget skills
   (2026-12-14-0622 lost con_carrera while training the rest). Logged as actor/anchor_kl.
5. Fine-grained score: ProtoMotions' score is only the success rate, and a clip only fails once the body drifts > 50 cm.
   That hides whether tracking improves (the checklist asks for < 10 cm), and a whole clip has to go from
   failing to succeeding for it to count (run 2026-11-25-1812: 196/208 -> 195/208, "no improvement").
   Here score = success - ERR_WEIGHT * mean position error (m). With ERR_WEIGHT=1 and 208 clips, lowering the mean
   error by 5 mm is worth the same as one more clip. This score also picks score_based.ckpt (the candidate).

Usage (from third_party/ProtoMotions or $PROTOMOTIONS_ROOT), same arguments as train_agent.py:
  TRAIN_MIN=35 WARMUP_EPOCHS=20 python <repo>/training/train_safe.py --robot-name anatomic_soma ...
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

TRAIN_MIN = float(os.environ.get("TRAIN_MIN", "35"))
WARMUP_EPOCHS = int(os.environ.get("WARMUP_EPOCHS", "20"))
FREEZE_NORM = os.environ.get("FREEZE_NORM", "1") == "1"
MARGIN = float(os.environ.get("ABORT_MARGIN", "0.05"))
PATIENCE = int(os.environ.get("ABORT_PATIENCE", "2"))
ERR_WEIGHT = float(os.environ.get("ERR_WEIGHT", "1.0"))
ANCHOR_COEF = float(os.environ.get("ANCHOR_COEF", "0"))


def anchor_kl(anchor, batch_td):
    """KL(anchor || current) per sample for Gaussians with the current std, mean over the batch.

    `batch_td` is the minibatch after the current actor's forward (has mean_action and action_std)."""
    import torch

    with torch.no_grad():
        ref = anchor.forward_deployable(batch_td.select(*anchor.deployable_in_keys).clone())["mean_action"]
    mu, std = batch_td["mean_action"], batch_td["action_std"].detach()
    return (((mu - ref) ** 2) / (2 * std ** 2)).sum(dim=-1).mean()


class SafeTrain:
    def __init__(self, save_dir: Path):
        self.save_dir = save_dir
        self.t0 = None
        self.frozen_lrs = None
        self.state = {"train_min": TRAIN_MIN, "warmup_epochs": WARMUP_EPOCHS, "margin": MARGIN,
                      "start_score": None, "best_score": None, "evals": [], "stopped": None,
                      "recipe": os.environ.get("RECIPE")}
        self.bad = 0
        self.anchor = None

    def _write(self):
        self.save_dir.mkdir(parents=True, exist_ok=True)
        (self.save_dir / "safe_train.json").write_text(json.dumps(self.state, indent=1))

    def _stop(self, agent, reason: str):
        if self.state["stopped"] is None:
            self.state["stopped"] = reason
            print(f"[train_safe] STOPPED: {reason}", flush=True)
            self._write()
        agent._should_stop = True

    def on_fit_start(self, agent):
        if FREEZE_NORM:
            n = 0
            for m in agent.model.modules():
                if hasattr(m, "_freeze_running"):
                    m._freeze_running = True
                    n += 1
            print(f"[train_safe] normalization frozen in {n} modules", flush=True)
            self.state["frozen_normalizers"] = n
        if ANCHOR_COEF > 0 and self.anchor is None:
            import copy

            self.anchor = copy.deepcopy(agent.actor_module).eval()
            for prm in self.anchor.parameters():
                prm.requires_grad_(False)
            self.state["anchor_coef"] = ANCHOR_COEF
            print(f"[train_safe] anchor: frozen copy of the starting actor, coefficient {ANCHOR_COEF}", flush=True)
        if WARMUP_EPOCHS > 0 and agent.current_epoch < WARMUP_EPOCHS:
            self.frozen_lrs = [g["lr"] for g in agent.actor_optimizer.param_groups]
            for g in agent.actor_optimizer.param_groups:
                g["lr"] = 0.0
            print(f"[train_safe] actor frozen for {WARMUP_EPOCHS} epochs (critic warm-up)", flush=True)

    def before_play_steps(self, agent):
        # The clock starts at epoch 1: epoch 0 includes the initial compilation (~4 min on the L4).
        if self.t0 is None and agent.current_epoch >= 1:
            self.t0 = time.time()
        if self.frozen_lrs is not None and agent.current_epoch >= WARMUP_EPOCHS:
            for g, lr in zip(agent.actor_optimizer.param_groups, self.frozen_lrs):
                g["lr"] = lr
            self.frozen_lrs = None
            print(f"[train_safe] epoch {agent.current_epoch}: actor unfrozen", flush=True)
        if self.t0 is not None and (time.time() - self.t0) / 60 >= TRAIN_MIN:
            self._stop(agent, f"time: {TRAIN_MIN:.0f} min of training")

    def on_eval_end(self, agent):
        score = getattr(agent.evaluator, "_last_score", None)
        if score is None:
            return
        score = float(score)
        ep = int(agent.current_epoch)
        self.state["err_weight"] = ERR_WEIGHT
        self.state["evals"].append({"epoch": ep, "score": round(score, 5),
                                    **getattr(agent.evaluator, "_last_detail", {})})
        if self.state["start_score"] is None:
            self.state["start_score"] = score
        if self.state["best_score"] is None or score >= self.state["best_score"]:
            self.state["best_score"] = score
        d = getattr(agent.evaluator, "_last_detail", {})
        print(f"[train_safe] eval epoch {ep}: {score:.4f} = success {d.get('success')} - error {d.get('gt_error_cm')} cm "
              f"(start {self.state['start_score']:.4f}, best {self.state['best_score']:.4f})", flush=True)
        if ep >= WARMUP_EPOCHS and score < self.state["start_score"] - MARGIN:
            self.bad += 1
            if self.bad >= PATIENCE:
                self._stop(agent, f"regressed: {score:.3f} < start {self.state['start_score']:.3f} - {MARGIN} "
                                  f"for {PATIENCE} evaluations in a row")
        else:
            self.bad = 0
        self._write()


def main() -> None:
    argv = sys.argv[1:]
    sys.path.insert(0, os.getcwd())  # the recipe imports examples.* from the ProtoMotions root
    name = argv[argv.index("--experiment-name") + 1] if "--experiment-name" in argv else "default"
    safe = SafeTrain(Path("results") / name)

    # Isaac Sim has to be imported before torch (same as protomotions/train_agent.py).
    from protomotions.launch.startup import simulator_from_argv
    from protomotions.utils.simulator_imports import import_simulator_before_torch

    app_launcher = import_simulator_before_torch(simulator_from_argv(argv))

    import lightning.fabric

    if os.environ.get("FORCE_CPU") == "1":  # local test on the Mac (no CUDA): Fabric on CPU
        orig_init = lightning.fabric.Fabric.__init__

        def cpu_init(self, *a, **k):
            k["accelerator"] = "cpu"
            orig_init(self, *a, **k)

        lightning.fabric.Fabric.__init__ = cpu_init
    from protomotions.agents.evaluators.base_evaluator import BaseEvaluator

    orig_eval = BaseEvaluator.evaluate

    def evaluate(self):
        result = orig_eval(self)
        logs = getattr(result, "logs", None) or {}
        succ, err = logs.get("eval/success_rate"), logs.get("eval/gt_error/mean")
        if result.score is not None and succ is not None and err is not None:
            result.score = float(succ) - ERR_WEIGHT * float(err)  # ProtoMotions picks score_based.ckpt with this
            detail = {"success": round(float(succ), 4), "gt_error_cm": round(100 * float(err), 2)}
            if getattr(result, "failed", None) is not None and getattr(result, "evaluated", None) is not None:
                bad = (result.failed & result.evaluated).nonzero().flatten().tolist()
                detail["failed_idx"] = bad  # index in the training .pt (motion_lib order)
            self._last_detail = detail
        self._last_score = getattr(result, "score", None)
        return result

    BaseEvaluator.evaluate = evaluate
    if ANCHOR_COEF > 0:
        from protomotions.agents.ppo.agent import PPO

        orig_extra = PPO.calculate_extra_actor_loss

        def calculate_extra_actor_loss(self, batch_td):
            loss, log = orig_extra(self, batch_td)
            if safe.anchor is not None:
                kl = anchor_kl(safe.anchor, batch_td)
                loss = loss + ANCHOR_COEF * kl
                log = {**log, "actor/anchor_kl": kl.detach()}
            return loss, log

        PPO.calculate_extra_actor_loss = calculate_extra_actor_loss
    orig_call = lightning.fabric.Fabric.call

    def call(self, hook_name, *args, **kwargs):
        out = orig_call(self, hook_name, *args, **kwargs)
        fn = getattr(safe, hook_name, None)
        if fn is not None and args:
            fn(args[0])
        return out

    lightning.fabric.Fabric.call = call
    from protomotions.launch.training import run

    try:
        run(argv, app_launcher)
    finally:
        if safe.state["stopped"] is None:
            safe.state["stopped"] = "finished normally"
        safe._write()


if __name__ == "__main__":
    from protomotions.launch.startup import run_reporting_failures

    run_reporting_failures(main)
