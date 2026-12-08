"""Phase 0 — RL fundamentals with the Gymnasium humanoid (MuJoCo) and PPO.

Three exercises, all on the Mac and without a GPU:

  stand   Stand still: no reward for moving forward, only for staying "alive" (upright).
  walk    Walk forward: the standard Humanoid-v5 reward.
  hack    A deliberately badly designed reward, to see how the agent cheats.

Concepts that show up (see phase0_basics/README.md):
  - Observation: what the agent "feels" (joint positions and velocities, etc.).
  - Action: what the agent decides (17 torques, one per motor).
  - Reward: the number that tells it whether it did well. The agent optimizes THAT, not what we meant.
  - PPO: the algorithm that adjusts the network to get more reward, without changing it abruptly.

Usage:
  uv run python train.py --task stand --steps 300000
  uv run tensorboard --logdir runs        (open http://localhost:6006)
"""

from __future__ import annotations

import argparse
from pathlib import Path

import gymnasium as gym
import numpy as np
from stable_baselines3 import PPO
from stable_baselines3.common.callbacks import CheckpointCallback
from stable_baselines3.common.env_util import make_vec_env
from stable_baselines3.common.vec_env import VecNormalize

RUNS = Path(__file__).parent / "runs"


class StandStillReward(gym.Wrapper):
    """Rewards standing with the torso high and still. Penalizes moving away from its spot."""

    def __init__(self, env: gym.Env):
        super().__init__(env)
        self._start_xy = None

    def reset(self, **kwargs):
        obs, info = self.env.reset(**kwargs)
        self._start_xy = self.unwrapped.data.qpos[0:2].copy()
        return obs, info

    def step(self, action):
        obs, _, terminated, truncated, info = self.env.step(action)
        data = self.unwrapped.data
        torso_z = data.qpos[2]
        drift = float(np.linalg.norm(data.qpos[0:2] - self._start_xy))
        speed = float(np.linalg.norm(data.qvel[0:2]))
        effort = float(np.square(action).sum())
        reward = (
            5.0                      # bonus for staying upright (the episode ends on a fall)
            + 2.0 * (torso_z - 1.0)  # torso high
            - 1.0 * drift            # don't drift from the start
            - 0.5 * speed            # don't move
            - 0.1 * effort           # don't waste energy
        )
        info.update(torso_z=torso_z, drift=drift)
        return obs, reward, terminated, truncated, info


class HackableReward(gym.Wrapper):
    """BADLY designed reward: only rewards the torso's forward velocity, without asking it
    to stay upright. It usually learns to dive forward or crawl: reward hacking."""

    def step(self, action):
        obs, _, terminated, truncated, info = self.env.step(action)
        reward = float(self.unwrapped.data.qvel[0])  # torso x velocity
        return obs, reward, terminated, truncated, info


def make_env(task: str, render_mode: str | None = None) -> gym.Env:
    if task == "walk":
        return gym.make("Humanoid-v5", render_mode=render_mode)
    if task == "stand":
        return StandStillReward(gym.make("Humanoid-v5", render_mode=render_mode, forward_reward_weight=0.0))
    if task == "hack":
        # The episode does not end on a fall: so the agent can "exploit" the reward on the ground.
        return HackableReward(gym.make("Humanoid-v5", render_mode=render_mode, terminate_when_unhealthy=False))
    raise ValueError(f"unknown task: {task}")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--task", choices=["stand", "walk", "hack"], default="stand")
    p.add_argument("--steps", type=int, default=300_000, help="total simulation steps")
    p.add_argument("--envs", type=int, default=8, help="parallel environments (CPU)")
    p.add_argument("--seed", type=int, default=0)
    args = p.parse_args()

    run_dir = RUNS / f"{args.task}_s{args.seed}"
    run_dir.mkdir(parents=True, exist_ok=True)

    venv = make_vec_env(lambda: make_env(args.task), n_envs=args.envs, seed=args.seed)
    # Normalizing observations and rewards helps PPO a lot on humanoids.
    venv = VecNormalize(venv, norm_obs=True, norm_reward=True, clip_obs=10.0)

    model = PPO(
        "MlpPolicy",
        venv,
        n_steps=2048,
        batch_size=512,
        n_epochs=10,
        learning_rate=3e-4,
        gamma=0.99,
        gae_lambda=0.95,
        clip_range=0.2,
        ent_coef=0.0,
        policy_kwargs=dict(net_arch=dict(pi=[256, 256], vf=[256, 256])),
        tensorboard_log=str(RUNS / "tb"),
        seed=args.seed,
        device="cpu",  # for small networks and CPU simulation, the CPU is faster than MPS
        verbose=1,
    )
    model.learn(
        total_timesteps=args.steps,
        tb_log_name=f"{args.task}_s{args.seed}",
        callback=CheckpointCallback(save_freq=max(50_000 // args.envs, 1), save_path=str(run_dir / "ckpt")),
        progress_bar=True,
    )
    model.save(run_dir / "final")
    venv.save(str(run_dir / "vecnormalize.pkl"))
    print(f"Saved to {run_dir}")


if __name__ == "__main__":
    main()
