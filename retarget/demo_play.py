"""Interactive demo (roadmap M2): drive the trained humanoid from the keyboard in the MuJoCo viewer.

Each number key queues a skill. The humanoid starts it from wherever it is: the skill's clip is turned to face the
humanoid's current heading and placed at its position, so actions chain without going back to the start. When a
skill ends it goes back to standing. Real physics: the tracker only sends motor targets; if it falls, the episode
resets (the fall is real, not hidden).

Keys: 1 walk · 2 jog · 3 run · 4 brake · 5 90° cut · 6 turn while running · 7 two-footed jump · 8 header jump ·
      9 kick motion · 0 walk backward. Viewer keys still work: R reset, J push, Q quit.

Usage (from the repo root, on the Mac; mjpython is required for the MuJoCo viewer on macOS):
  make demo                                   # approved model in data/approved/ (aws s3 sync, see Makefile)
  CHECKPOINT=path/to/inference_last.ckpt make demo
"""
from __future__ import annotations

import math
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
PM = Path(os.environ.get("PM_ROOT", REPO / "third_party" / "ProtoMotions"))
PY = Path(os.environ.get("PY_BIN", REPO / "phase0_basics" / ".venv" / "bin" / "python"))
CKPT = Path(os.environ.get("CHECKPOINT", REPO / "data" / "approved" / "inference_last.ckpt")).resolve()
CLIPS = REPO / "data" / "cmu_motions"

IDLE = ("Stand", "de_pie", "140_06")
test = os.environ.get("DEMO_TEST")  # jog | run | push | jump | random (see retarget/endurance_eval.py)
TEST_SECONDS = {"jog": 60, "run": 60, "push": 300, "jump": 45, "random": 300}
PUSH_N = float(os.environ.get("PUSH_N", "300"))  # 300 N for 0.1 s = 30 N·s, a firm shove for a ~70 kg body
import random as _random
rng = _random.Random(int(os.environ.get("DEMO_SEED", "0")))
SKILLS = {  # key -> (label, skill dir in data/cmu_motions, CMU trial); clips that pass in the run reports
    "1": ("Walk", "caminar", "35_01"),
    "2": ("Jog", "trotar", "35_18"),
    "3": ("Run", "correr_recto", "127_09"),
    "4": ("Brake to a stop", "frenar_en_seco", "127_05"),
    "5": ("90° cut", "corte_90_trote", "16_44"),
    "6": ("Turn while running", "giro_corriendo", "127_16"),
    "7": ("Two-footed jump", "dos_pies", "124_11"),
    "8": ("Header jump", "cabecear", "13_12"),
    "9": ("Kick motion", "patear_balon_futbol", "10_01"),
    "0": ("Walk backward", "hacia_atras", "69_34"),
}


def build_motion_lib(tmp: Path) -> tuple[Path, list[str], list[int]]:
    """Packs the idle clip and every skill clip into one motion library.

    Returns the library, the label per motion id and the motion id per entry (idle first, then SKILLS in key order).
    ProtoMotions orders the clips as the file system lists them, so the ids are read back from the packed library.
    """
    src = tmp / "clips"
    src.mkdir()
    entries = [IDLE] + [SKILLS[k] for k in sorted(SKILLS)]
    for i, (_, skill, trial) in enumerate(entries):
        f = CLIPS / skill / f"cmu_{trial}.motion"
        if not f.is_file():
            sys.exit(f"Missing clip {f}: run the retargeting first (make retarget-cmu or scripts/fetch_cmu.sh).")
        shutil.copy(f, src / f"{i:02d}_{skill}.motion")
    lib = tmp / "demo_motions.pt"
    subprocess.run([str(PY), "protomotions/components/motion_lib.py", "--motion-path", str(src), "--output-file", str(lib)],
                   cwd=PM, check=True, capture_output=True)
    import torch
    packed = torch.load(lib, map_location="cpu", weights_only=False)
    files = [Path(f).name for f in (packed if isinstance(packed, dict) else vars(packed))["motion_files"]]
    ids = [next(j for j, f in enumerate(files) if f.startswith(f"{i:02d}_")) for i in range(len(entries))]
    labels = [""] * len(files)
    for i, j in enumerate(ids):
        labels[j] = entries[i][0]
    return lib, labels, ids


def main() -> None:
    if not CKPT.is_file():
        sys.exit(f"No checkpoint at {CKPT}. Download the approved model first (make demo-model) or set CHECKPOINT.")
    tmp = Path(tempfile.mkdtemp(prefix="humanoid-demo-"))
    lib, labels, ids = build_motion_lib(tmp)
    idle = ids[0]
    sys.path.insert(0, str(PM))
    os.chdir(PM)

    import torch
    from protomotions.envs.motion_manager import mimic_motion_manager as mmm
    from protomotions.simulator.mujoco import keyboard as kb
    from protomotions.simulator.mujoco import simulator as simmod

    g = {"mm": None, "quat": None, "queue": [], "current": idle, "pristine": None, "steps": 0, "falls": 0}
    key_to_id = {k: ids[1 + i] for i, k in enumerate(sorted(SKILLS))}
    brake = key_to_id["1"]  # walk: slows the stride down before standing

    # Number keys go to the demo; every other key keeps its ProtoMotions meaning (R reset, J push, Q quit...).
    orig_on_key = kb.MujocoViewerKeyboard.on_key

    def on_key(self, keycode: int) -> None:
        ch = chr(keycode) if 33 <= keycode <= 126 else ""
        if ch in key_to_id:
            print(f"[key {ch}] {labels[key_to_id[ch]]}", flush=True)  # shows in the terminal that the viewer got it
            g["queue"].append(key_to_id[ch])
        else:
            orig_on_key(self, keycode)

    kb.MujocoViewerKeyboard.on_key = on_key

    orig_physics = simmod.MujocoSimulator._physics_step

    def physics(self):
        orig_physics(self)
        g["quat"] = self.data.qpos[3:7].copy()  # MuJoCo order: w, x, y, z
        g["dof"] = self.data.qpos[7:].copy()
        g["vel"] = self.data.qvel[0:3].copy()
        g["z"] = float(self.data.qpos[2])
        if test == "push":  # a 0.1 s shove on the pelvis every 3 s, random horizontal direction
            k = g["steps"] % 90
            if k == 0 and g["steps"] >= 90:
                a = rng.uniform(0, 2 * math.pi)
                g["push_dir"] = (math.cos(a), math.sin(a))
                g["pushes"] = g.get("pushes", 0) + 1
            self.data.xfrc_applied[1, :3] = ([PUSH_N * g["push_dir"][0], PUSH_N * g["push_dir"][1], 0.0]
                                             if k < 3 and "push_dir" in g else [0.0, 0.0, 0.0])
        # Inference does not end the episode on a fall, so a fallen humanoid would lie there: after 1 s on the ground
        # (pelvis under 35 cm) the demo presses R, which restarts it standing.
        g["down"] = g.get("down", 0) + 1 if self.data.qpos[2] < 0.35 else 0
        if g["down"] == 30:
            g["falls"] += 1
            g.setdefault("fall_times", []).append(round(g["steps"] / 30, 1))
            print(f"! fell during {labels[g['current']]}: restarting standing", flush=True)
            self.user_interface.handle_key_press("R")

    simmod.MujocoSimulator._physics_step = physics

    record = os.environ.get("DEMO_RECORD")
    frames = []
    if record:
        import mujoco

        def physics_rec(self):
            physics(self)
            if g.get("r") is None:
                self.model.vis.global_.offwidth = max(self.model.vis.global_.offwidth, 960)
                self.model.vis.global_.offheight = max(self.model.vis.global_.offheight, 540)
                g["r"] = mujoco.Renderer(self.model, height=540, width=960)
                cam = mujoco.MjvCamera()
                cam.type = mujoco.mjtCamera.mjCAMERA_FREE
                cam.distance, cam.elevation, cam.azimuth = 5.0, -15.0, 135.0
                g["cam"], g["sub"] = cam, 0
            g["sub"] += 1
            if True:  # called once per control step (30 Hz)
                g["cam"].lookat[:] = 0.9 * g["cam"].lookat + 0.1 * self.data.qpos[0:3] if frames else self.data.qpos[0:3]
                g["cam"].lookat[2] = 0.9
                g["r"].update_scene(self.data, camera=g["cam"])
                frames.append((g["r"].render().copy(), labels[g["current"]]))

        simmod.MujocoSimulator._physics_step = physics_rec

    def finish():
        if record:
            from PIL import Image, ImageDraw
            ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "960x540",
                                   "-r", "30", "-i", "-", "-c:v", "libx264", "-pix_fmt", "yuv420p", record], stdin=subprocess.PIPE)
            for f, label in frames:
                im = Image.fromarray(f)
                ImageDraw.Draw(im).text((15, 15), label, fill=(255, 255, 255))
                ff.stdin.write(im.tobytes())
            ff.stdin.close()
            ff.wait()
        if test:
            import json
            secs = round(g["steps"] / 30, 1)
            times = [0.0] + g.get("fall_times", []) + [secs]
            res = {"test": test, "seconds": secs, "falls": g["falls"], "fall_times": g.get("fall_times", []),
                   "longest_upright_s": round(max(b - a for a, b in zip(times, times[1:])), 1)}
            if test == "push":
                res.update(pushes=g.get("pushes", 0), push_newtons=PUSH_N)
            if test == "jump":
                res.update(jumps=g.get("jumps", 0), best_jump_cm=round(100 * max(g.get("jump_rise", [0.0])), 1),
                           jump_rise_cm=[round(100 * r, 1) for r in g.get("jump_rise", [])])
            print("ENDURANCE_RESULT " + json.dumps(res), flush=True)
        else:
            print(f"Scripted demo done: keys {script}, falls {g['falls']}", flush=True)
        shutil.rmtree(tmp, ignore_errors=True)
        os._exit(0)

    orig_init = mmm.MimicMotionManager.__init__

    def init(self, *a, **kw):
        orig_init(self, *a, **kw)
        g["mm"] = self
        ml = self.motion_lib
        g["pristine"] = {n: getattr(ml, n).clone() for n in ("gts", "grs", "gvs", "gavs")}
        if getattr(ml, "lrs", None) is not None:
            g["pristine"]["lrs"] = ml.lrs.clone()
        g["queue"].append(idle)  # start standing
        print("\nDemo ready. Click the 3D window first (keys typed in this terminal do nothing). Keys: " + " · ".join(f"{k} {SKILLS[k][0]}" for k in sorted(SKILLS)) + "\n", flush=True)

    mmm.MimicMotionManager.__init__ = init

    def yaw_xyzw(q):  # q[..., 4] in x, y, z, w (ProtoMotions)
        x, y, z, w = q.unbind(-1)
        return torch.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))

    def quat_mul_xyzw(a, b):
        ax, ay, az, aw = a.unbind(-1)
        bx, by, bz, bw = b.unbind(-1)
        return torch.stack([aw * bx + ax * bw + ay * bz - az * by,
                            aw * by - ax * bz + ay * bw + az * bx,
                            aw * bz + ax * by - ay * bx + az * bw,
                            aw * bw - ax * bx - ay * by - az * bz], -1)

    def face_humanoid(mid: int, f0: int = 0) -> None:
        """Turns clip `mid` (from its pristine copy) so its frame `f0` faces where the humanoid faces now."""
        ml, p = g["mm"].motion_lib, g["pristine"]
        s = int(ml.length_starts[mid]); e = s + int(ml.motion_num_frames[mid])
        if g["quat"] is None:
            return
        w, x, y, z = (float(v) for v in g["quat"])
        yaw_h = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
        d = yaw_h - float(yaw_xyzw(p["grs"][s + f0, 0]))
        c, sn = math.cos(d), math.sin(d)
        rot = torch.tensor([[c, -sn, 0.0], [sn, c, 0.0], [0.0, 0.0, 1.0]], dtype=p["gts"].dtype, device=p["gts"].device)
        pivot = p["gts"][s + f0, 0].clone()
        pivot[2] = 0.0
        ml.gts[s:e] = (p["gts"][s:e] - pivot) @ rot.T + pivot
        ml.gvs[s:e] = p["gvs"][s:e] @ rot.T
        ml.gavs[s:e] = p["gavs"][s:e] @ rot.T
        qz = torch.tensor([0.0, 0.0, math.sin(d / 2), math.cos(d / 2)], dtype=p["grs"].dtype, device=p["grs"].device)
        ml.grs[s:e] = quat_mul_xyzw(qz.expand_as(p["grs"][s:e]), p["grs"][s:e])
        if "lrs" in p:
            ml.lrs[s:e, 0] = quat_mul_xyzw(qz.expand_as(p["lrs"][s:e, 0]), p["lrs"][s:e, 0])

    def best_start(mid: int) -> int:
        """Motion matching: the frame of clip `mid` (first 70%) whose joint angles and speed are closest to the
        humanoid's now. Starting a clip at its first frame from an unrelated pose made the humanoid fall."""
        ml = g["mm"].motion_lib
        s = int(ml.length_starts[mid]); n = int(ml.motion_num_frames[mid])
        if g.get("dof") is None or ml.dps.shape[1] != len(g["dof"]):
            return 0
        last = max(1, int(n * 0.7))
        dof = torch.as_tensor(g["dof"], dtype=ml.dps.dtype, device=ml.dps.device)
        pose = (ml.dps[s:s + last] - dof).pow(2).mean(-1)
        speed_now = float(torch.as_tensor(g["vel"][:2]).norm())
        speed = (g["pristine"]["gvs"][s:s + last, 0, :2].norm(dim=-1) - speed_now).pow(2)
        return int(torch.argmin(pose + 0.1 * speed))

    def start(mid: int) -> None:
        mm = g["mm"]
        f0 = best_start(mid)
        face_humanoid(mid, f0)
        env0 = torch.zeros(1, dtype=torch.long, device=mm.motion_ids.device)
        dt = float(mm.motion_lib.motion_dt[mid])
        mm.assign(env0, motion_ids=torch.full_like(env0, mid),
                  motion_times=torch.full((1,), f0 * dt, device=mm.motion_times.device))
        if mid != g["current"] or mid != idle:
            print(f"> {labels[mid]}", flush=True)
        g["current"] = mid

    orig_post = mmm.MimicMotionManager.post_physics_step

    script = [k for k in os.environ.get("DEMO_KEYS", "").split(",") if k in key_to_id]
    every = float(os.environ.get("DEMO_EVERY", "3"))
    # Endurance tests (DEMO_TEST=...): fixed, seeded, headless; they print one ENDURANCE_RESULT json line.
    loop = {"jog": key_to_id["2"], "run": key_to_id["3"], "push": key_to_id["2"]}.get(test)  # back to back, no stop (push: while jogging)
    duration = float(os.environ.get("DEMO_SECONDS", TEST_SECONDS.get(test, 0)))

    def post(self):
        orig_post(self)
        if self is not g["mm"]:
            return
        g["steps"] += 1
        t = g["steps"] * self.env_dt
        if test:
            if t >= duration:
                finish()
            if test == "jump":
                # The two-footed jump clip (CMU 124_11, 8.3 s, several jumps, reference pelvis up to ~30 cm above
                # standing) played whole, from standing, every 10.5 s.
                k = (g["steps"] - 60) % 315
                if g["steps"] >= 60 and k == 0:
                    g["queue"].append(key_to_id["7"]); g["jumps"] = g.get("jumps", 0) + 1
                    g["base_z"] = g["z"]; g["peak_z"] = g["z"]
                elif "peak_z" in g:
                    g["peak_z"] = max(g["peak_z"], g["z"])
                    if k == 314:
                        g.setdefault("jump_rise", []).append(g["peak_z"] - g["base_z"])
            if test == "random" and g["steps"] % 90 == 45:
                g["queue"].append(key_to_id[rng.choice(sorted(key_to_id))])
            if loop is not None and g["current"] != loop and not g["queue"] and g["steps"] >= 30:
                g["queue"].append(loop)  # at the start and again after each fall: keep jogging / running
        if script and t >= every * (len(g.get("pressed", [])) + 1):
            g.setdefault("pressed", []).append(script[len(g["pressed"])] if len(g["pressed"]) < len(script) else None)
            if g["pressed"][-1] is None:
                finish()
            g["queue"].append(key_to_id[g["pressed"][-1]])
        if g["queue"]:
            start(g["queue"].pop(0))
            return
        end = float(self.motion_lib.motion_lengths[self.motion_ids[0]])
        if float(self.motion_times[0]) + 2 * self.env_dt >= end:
            # At speed, go through "Brake to a stop" (matched to the current stride) before standing: the standing
            # clip has no moving frame to match, and run -> stand fell in 3 of 3 tries (2026-12-17).
            moving = g.get("vel") is not None and float(torch.as_tensor(g["vel"][:2]).norm()) > 1.2
            if loop is not None and g["current"] == loop:
                start(loop)
            else:
                start(brake if moving and g["current"] != brake else idle)

    mmm.MimicMotionManager.post_physics_step = post

    orig_sample = mmm.MimicMotionManager.sample_motions

    def sample(self, env_ids, new_motion_ids=None):
        # After a fall the episode restarts standing, not on a random clip.
        if self is g["mm"]:
            new_motion_ids = torch.full_like(env_ids, idle)
            g["current"] = idle
        orig_sample(self, env_ids, new_motion_ids)

    mmm.MimicMotionManager.sample_motions = sample
    # A finished clip never ends the episode here: the demo chains the next one instead. Falls still reset it.
    mmm.MimicMotionManager.get_done_tracks = lambda self, env_ids=None: (
        torch.zeros_like(self.motion_ids if env_ids is None else self.motion_ids[env_ids], dtype=torch.bool))

    sys.argv = ["inference_agent.py", "--simulator", "mujoco", "--checkpoint", str(CKPT), "--motion-file", str(lib),
                "--num-envs", "1"] + (["--headless"] if script or test else []) + ["--overrides",
                "env.motion_manager.realign_motion_with_humanoid_on_each_step=True",
                "env.motion_manager.init_start_prob=1.0",
                "env.max_episode_length=1000000"]
    if test:  # inference seeds nothing: without this, two identical test runs gave different falls (2026-12-17)
        import random
        import numpy as np
        seed = int(os.environ.get("DEMO_SEED", "0"))
        random.seed(seed); np.random.seed(seed); torch.manual_seed(seed)
        torch.set_num_threads(1)  # same float reduction order whatever the machine or the number of parallel tests
    import runpy
    try:
        runpy.run_path("protomotions/inference_agent.py", run_name="__main__")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main()
