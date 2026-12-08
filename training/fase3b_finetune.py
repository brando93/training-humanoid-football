"""FINE-TUNING recipe for the Anatomical SOMA tracker (Phase 3b). Inherits NVIDIA's recipe
(examples/experiments/mimic/anatomical_soma_fsq_mimic.py) and changes only what is needed to fine-tune without
destroying what the model already knows:

- Actor learning rate 10x lower (5e-4 -> 5e-5; the Adam part 1e-4 -> 1e-5): the original recipe is for
  training from scratch; with it the first step had KL 0.99 and deformed the policy.
- Internal evaluation every EVAL_EVERY epochs (60; the original: every 200), so training can stop in time and keep
  the best model (score_based.ckpt).
Critic warm-up (actor frozen at the start), stop-on-regression and the time limit are applied by
training/train_safe.py.

Lesson (run 2026-11-23-0546, 47/53 -> 0/53 clips): with the original rate the first PPO step deformed the
policy (KL 0.99, 87% clipping) and the normalization statistics drifted toward our few clips.
(The NVIDIA checkpoint DOES include a critic; the initial diagnosis that blamed it was wrong.)
"""
import os

from examples.experiments.mimic.anatomical_soma_fsq_mimic import *  # noqa: F401,F403
from examples.experiments.mimic import anatomical_soma_fsq_mimic as base

ACTOR_LR = float(os.environ.get("FT_ACTOR_LR", "5e-5"))
ACTOR_ADAM_LR = float(os.environ.get("FT_ACTOR_ADAM_LR", "1e-5"))
EVAL_EVERY = int(os.environ.get("FT_EVAL_EVERY", "60"))  # each evaluation costs ~3.3 min of L4. With 40 there were 3 per 35-min run; with 60 there are 2 and ~19 more epochs (E4)


def agent_config(robot_cfg, env_cfg, args):
    cfg = base.agent_config(robot_cfg, env_cfg, args)
    cfg.model.actor_optimizer.lr = ACTOR_LR
    cfg.model.actor_optimizer.adam_lr = ACTOR_ADAM_LR
    cfg.evaluator.eval_metrics_every = EVAL_EVERY
    return cfg


def configure_robot_and_simulator(robot_cfg, simulator_cfg, args):
    base.configure_robot_and_simulator(robot_cfg, simulator_cfg, args)
    if os.environ.get("LOCAL_SMOKE") == "1":  # local test in MuJoCo (does not support mass randomization)
        simulator_cfg.domain_randomization = None
