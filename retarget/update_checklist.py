"""Builds docs/skills_checklist.md from configs/skills_checklist.yaml and a measurement from
retarget/eval_repeat.py. Checks are computed, never set by hand.

Check = "Does it" (100% success on every try, >= MIN_RUNS per clip, mean error < 10 cm)
        AND "Natural" (Brandon's latest naturalness score >= NATURAL_MIN; physical metrics come later).
The history (date of the first check, and whether it was lost) lives in docs/checklist_history.json.

Usage: phase0_basics/.venv/bin/python retarget/update_checklist.py data/cmu_motions/repeat_baseline_v0.json "NVIDIA tracker (no fine-tuning)"
"""
from __future__ import annotations

import json
import sys
from collections import defaultdict
from datetime import date
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[1]
CFG = REPO / "configs" / "skills_checklist.yaml"
OUT = REPO / "docs" / "skills_checklist.md"
HIST = REPO / "docs" / "checklist_history.json"
MIN_RUNS = 5
MAX_ERR_CM = 10.0
BALL_STAGE = "stage_3_ball"
CONTACT_STAGE = "stage_4_contact"
LATER_STAGES = (BALL_STAGE, CONTACT_STAGE)  # not measured until their turn (scaling roadmap in docs/plan.md)
STAGES = {
    "stage_1_human_movement": "Stage 1 — Move like a human, naturally",
    "stage_2_athletic_football": "Stage 2 — Athletic movement for football (no ball)",
    BALL_STAGE: "Stage 3 — The ball",
    CONTACT_STAGE: "Stage 4 — Physical duels (1 vs 1, needs an opponent)",
}
GROUPS = {
    "posture_and_balance": "Posture and balance", "walking": "Walking", "running": "Running", "jumping": "Jumping",
    "ground": "Ground", "speed": "Speed", "agility": "Agility", "jumps": "Jumps", "technique": "Technique",
    "physics": "Ball physics", "basics_B0_B5": "Ball basics (B0–B5)", "play_B6_B9": "Play (B6–B9)",
    "body_and_arms": "Body and arms", "shielding": "Shielding the ball", "arm_duels": "Arm duels",
}
NATURAL_MIN = 4  # Brandon's score (1-5) from which a skill counts as natural
REVIEWS = REPO / "docs" / "naturalness_reviews.json"  # written by retarget/apply_review.py


def load_natural() -> dict[str, dict]:
    """For now "natural" = Brandon's latest visual score on a run PR. Physical metrics
    (foot sliding, forces, smoothness) will be added once the evaluator exists."""
    return json.loads(REVIEWS.read_text()) if REVIEWS.exists() else {}


def skill_stats(result: dict) -> dict[str, dict]:
    if "skills" in result and "clips" not in result:  # metrics.json from reports/runs/<id>/ (for Actions)
        return {k: {"rate": v["rate"], "err_cm": v["err_cm"], "n1": v.get("does_it", v.get("lo_hace")), "fail": v["fail"],
                    "min_runs": MIN_RUNS, "clips": None} for k, v in result["skills"].items()}
    agg: dict[str, dict] = defaultdict(lambda: {"runs": 0, "ok": 0, "err": [], "clips": 0, "min_runs": 10**9, "fail": []})
    for key, c in result["clips"].items():
        s = agg[c["skill"]]
        runs = c["runs"]
        s["clips"] += 1
        s["runs"] += len(runs)
        s["min_runs"] = min(s["min_runs"], len(runs))
        ok = sum(r["ok"] for r in runs)
        s["ok"] += ok
        s["err"] += [r["gt_mean_cm"] for r in runs if r["ok"] and r["gt_mean_cm"] is not None]
        if ok < len(runs):
            s["fail"].append(f"{key.split('/')[-1]} ({ok}/{len(runs)})")
    for s in agg.values():
        s["rate"] = s["ok"] / s["runs"] if s["runs"] else 0.0
        s["err_cm"] = sum(s["err"]) / len(s["err"]) if s["err"] else None
        s["n1"] = s["rate"] == 1.0 and s["min_runs"] >= MIN_RUNS and s["err_cm"] is not None and s["err_cm"] < MAX_ERR_CM
    return agg


def main() -> None:
    src = Path(sys.argv[1]).resolve()
    label = sys.argv[2] if len(sys.argv) > 2 else src.stem
    stats = skill_stats(json.loads(src.read_text()))
    cfg = yaml.safe_load(CFG.read_text())
    hist = json.loads(HIST.read_text()) if HIST.exists() else {}
    natural = load_natural()
    today = date.today().isoformat()

    rows, total, done, does = [], 0, 0, 0
    for stage, groups in cfg.items():
        rows.append(f"\n## {STAGES.get(stage, stage)}\n")
        rows.append("| | Skill | Does it | Natural | On command | Robust | Detail |")
        rows.append("|---|---|---|---|---|---|---|")
        for group, items in groups.items():
            rows.append(f"| | **{GROUPS.get(group, group)}** | | | | | |")
            for it in items:
                total += 1
                h = hist.setdefault(it["id"], {})
                s = stats.get(it["eval"]) if it["eval"] else None
                r = natural.get(it["id"])
                nat = None if r is None else r["score"] >= NATURAL_MIN
                nat_txt = "⬜" if s is None else ("⏳ no score" if r is None else f"{'✅' if nat else '❌'} {r['score']}/5")
                if s is None:
                    does_txt, check = "⬜ untested", "⬜"
                    detail = "No clips yet" if stage not in LATER_STAGES else "Waiting for its stage"
                else:
                    pct = f"{s['rate'] * 100:.0f}%"
                    err = f"{s['err_cm']:.1f} cm" if s["err_cm"] is not None else "—"
                    mark = "✅" if s["n1"] else ("🟡" if s["rate"] > 0 else "❌")
                    does_txt = f"{mark} {pct} · {err}"
                    does += s["n1"]
                    full = s["n1"] and nat is True
                    if full:
                        h.setdefault("check_first", today)
                        h.pop("check_lost", None)
                        done += 1
                        check = "✅"
                    else:
                        if "check_first" in h:
                            h["check_lost"] = today
                        check = "🟡" if s["rate"] > 0 else "❌"
                    why = []
                    if s["rate"] < 1:
                        why.append("fails: " + ", ".join(s["fail"]))
                    if s["err_cm"] is not None and s["err_cm"] >= MAX_ERR_CM:
                        why.append(f"error ≥ {MAX_ERR_CM:.0f} cm")
                    if s["min_runs"] < MIN_RUNS:
                        why.append(f"only {s['min_runs']} tries per clip")
                    if s["n1"] and nat is None:
                        why.append("does it; your naturalness score is missing")
                    if r is not None:
                        why.append(f"scored {r['date']} (run {r['run_id']})")
                        if r.get("defects"):
                            why.append("defects: " + ", ".join(r["defects"]))
                    first = f"checked since {h['check_first']}" if full else ""
                    lost = f"⚠️ lost the check on {h['check_lost']}" if h.get("check_lost") else ""
                    detail = "; ".join(x for x in [first, lost, *why] if x)
                rows.append(f"| {check} | {it['name']} | {does_txt} | {nat_txt} | ⬜ | ⬜ | {detail} |")
    HIST.write_text(json.dumps(hist, indent=2, ensure_ascii=False) + "\n")

    head = [
        "# Football player skills checklist",
        "",
        f"Latest measurement: **{label}** ({today}), file `{src.relative_to(REPO) if src.is_absolute() else src}`.",
        f"**Checked: {done} of {total}.** Does it (naturalness not yet scored): {does}.",
        "",
        "Order: first move like a human, naturally (stage 1), then athletic movement for football (stage 2),",
        "then the ball (stage 3). Checks are computed by `retarget/update_checklist.py`; never edited by hand.",
        "",
        "A skill gets ✅ only when it meets **both** columns:",
        f"- **Does it:** tracks its clips in MuJoCo with 100% success on every try (at least {MIN_RUNS} per clip) "
        f"and mean position error < {MAX_ERR_CM:.0f} cm. Format: success · mean error.",
        "- **Natural:** moves like a real human, measured with physics: no foot sliding, smoothness like the "
        "real human's, joint and contact forces in human ranges, and Brandon's visual score. "
        f"Today your score in each run PR's review counts: ≥ {NATURAL_MIN}/5 = natural. Physical metrics will be added later.",
        "- Later: **on command** (responds to commands) and **robust** (withstands pushes and variations).",
        "- ✅ achieved · 🟡 sometimes · ❌ no · ⬜ not tested yet.",
    ]
    OUT.write_text("\n".join(head + rows) + "\n")
    print(f"{OUT}: checked {done}/{total}, does it {does}")


if __name__ == "__main__":
    main()
