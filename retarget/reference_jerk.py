"""Jerk of REAL human motion (reference clips), with the same ProtoMotions metric as the simulation.

It is a naturalness yardstick: if the simulated humanoid has as much high jerk as the real human, it moves
just as smoothly; if it has much more, it looks robotic or shaky.
Writes data/cmu_motions/reference_jerk.json: {skill/trial: % of 0.4 s windows with high jerk}.
"""
import json
import sys
from pathlib import Path

import torch

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "third_party" / "ProtoMotions"))
from protomotions.agents.evaluators.smoothness_calculator import SmoothnessCalculator  # noqa: E402

MOTIONS = REPO / "data" / "cmu_motions"
DT = 1 / 30  # the evaluator measures at the control frequency (30 Hz)


def ref_jerk_pct(motion_file: Path) -> float:
    m = torch.load(motion_file, map_location="cpu", weights_only=False)
    pos = torch.as_tensor(m["rigid_body_pos"], dtype=torch.float32)  # [T, cuerpos, 3]
    calc = SmoothnessCalculator(torch.device("cpu"), dt=DT)  # 0.4 s window, threshold 6500, like the evaluator
    w = calc._compute_windowed_normalized_jerk(pos, max(4, round(calc.window_sec / DT)))
    return calc._compute_high_jerk_frame_percentage(w)


def main() -> None:
    out = {}
    for f in sorted(MOTIONS.glob("*/cmu_*.motion")):
        if f.parent.name.startswith("_"):
            continue
        out[f"{f.parent.name}/{f.stem.removeprefix('cmu_')}"] = round(ref_jerk_pct(f), 2)
    (MOTIONS / "reference_jerk.json").write_text(json.dumps(out, indent=1))
    vals = list(out.values())
    print(f"{len(vals)} clips | real-human high jerk: mean {sum(vals)/len(vals):.1f}%  min {min(vals):.1f}%  max {max(vals):.1f}%")


if __name__ == "__main__":
    main()
