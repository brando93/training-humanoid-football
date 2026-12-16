"""Second measurement for borderline skills, so measurement noise does not decide a run.

A skill is borderline when its "does it" differs from the approved model's (gained or lost) or its mean error is
within BORDER_CM of the MAX_ERR_CM limit. Its clips get REPEATS more tries (default 5) and the tries are merged into
the run's evaluation file, so the verdict uses 10 tries for exactly the skills where 5 were not enough.
Measuring everything ×10 would take ~3-4 h and exceed the measure-run timeout; borderline skills are usually 0-3.

Usage: python retarget/remeasure_borderline.py data/cmu_motions/repeat_<run>.json <prev_eval.json>
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from update_checklist import MAX_ERR_CM, skill_stats  # noqa: E402

BORDER_CM = float(os.environ.get("BORDER_CM", "1.0"))


def borderline(stats: dict, prev: dict) -> list[str]:
    out = []
    for k, s in stats.items():
        p = prev.get(k)
        flipped = p is not None and bool(s["n1"]) != bool(p["n1"])
        near = s["err_cm"] is not None and abs(s["err_cm"] - MAX_ERR_CM) < BORDER_CM
        if flipped or near:
            out.append(k)
    return sorted(out)


def merge(main: dict, extra: dict) -> dict:
    for key, c in extra["clips"].items():
        main["clips"][key]["runs"] += c["runs"]
    for r in main["clips"].values():
        r["success"] = sum(x["ok"] for x in r["runs"]) / len(r["runs"])
        j = [x["jerk_pct"] for x in r["runs"] if x["jerk_pct"] is not None]
        r["jerk_pct"] = round(sum(j) / len(j), 2) if j else None
    by = defaultdict(list)
    for r in main["clips"].values():
        by[r["skill"]] += [x["ok"] for x in r["runs"]]
    main["skills"] = {s: round(sum(v) / len(v), 3) for s, v in sorted(by.items())}
    return main


def main() -> None:
    path, prev_path = Path(sys.argv[1]), Path(sys.argv[2])
    result = json.loads(path.read_text())
    prev = skill_stats(json.loads(prev_path.read_text())) if prev_path.exists() else {}
    skills = borderline(skill_stats(result), prev)
    if not skills:
        print("No borderline skills: nothing to re-measure.")
        return
    trials = sorted({k.split("/")[-1] for k, c in result["clips"].items() if c["skill"] in skills})
    print(f"Borderline skills {skills}: {len(trials)} clips get {os.environ.get('REPEATS', '5')} more tries", flush=True)
    tag = path.stem + "_extra"
    subprocess.run([sys.executable, str(Path(__file__).parent / "eval_repeat.py"), tag, *trials], check=True)
    extra_path = path.parent / f"{tag}.json"
    extra = json.loads(extra_path.read_text())
    extra["clips"] = {k: v for k, v in extra["clips"].items() if v["skill"] in skills}  # a trial can be in two skills
    merged = merge(result, extra)
    merged["remeasured"] = skills
    path.write_text(json.dumps(merged, indent=2))
    extra_path.unlink()
    print(f"Merged: {', '.join(f'{s} {merged['skills'][s]*100:.0f}%' for s in skills)}")


if __name__ == "__main__":
    main()
