"""Report of a training run for review in a PR: clips per skill, checklist, metrics and review template.

Produces:
  reports/runs/<run_id>/README.md    report (goes in the PR; images point to the `media` branch)
  reports/runs/<run_id>/metrics.json summary per skill
  <media_dir>/runs/<run_id>/*.gif|mp4 clips (published to the `media` branch, which only keeps the latest runs)

Usage:
  phase0_basics/.venv/bin/python retarget/make_run_report.py --eval data/cmu_motions/repeat_baseline_v0.json \
      --run-id 2026-11-22-base --label "NVIDIA tracker, no fine-tuning" --media-dir /path/to/media
  (CHECKPOINT=... in the environment to record our own tracker)
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[1]
# Skills the robot must never lose: losing one rejects the run whatever it gains.
BASIC_SKILLS = {"de_pie", "caminar", "levantarse"}
# A skill only counts as lost for the automatic rejection if it really got worse: it fails some try, or its error
# exceeds the limit by more than this margin. 2026-12-14-0622 was rejected for 10.3 cm vs 10 cm (3 mm of noise).
LOSS_MARGIN_CM = float(os.environ.get("LOSS_MARGIN_CM", "1.0"))
PY = Path(os.environ.get("PY_BIN", REPO / "phase0_basics" / ".venv" / "bin" / "python"))  # on the instance: /opt/humanoid/venv/bin/python
MOTIONS = Path(os.environ.get("MOTIONS_DIR", REPO / "data" / "cmu_motions")).resolve()
GH_REPO = os.environ.get("GH_REPO", "brando93/training-humanoid-football")
MAX_SECONDS = 8.0
sys.path.insert(0, str(Path(__file__).parent))
from update_checklist import GROUPS, LATER_STAGES, MAX_ERR_CM, STAGES, skill_stats  # noqa: E402


def media_url(run_id: str, name: str) -> str:
    return f"https://github.com/{GH_REPO}/blob/media/runs/{run_id}/{name}?raw=true"


def pick_clips(result: dict, skill: str) -> list[tuple[str, str]]:
    """A representative clip that succeeds (the longest) and, if any, one that fails."""
    clips = [(t.split("/")[-1], c) for t, c in result["clips"].items() if c["skill"] == skill]
    rep = json.loads((MOTIONS / "retarget_report.json").read_text())
    dur = lambda t: rep.get(f"{skill}/{t}", {}).get("duration_s", 0)  # noqa: E731
    good = sorted([t for t, c in clips if c["success"] == 1.0], key=dur, reverse=True)
    bad = sorted([(c["success"], t) for t, c in clips if c["success"] < 1.0])
    out = [(good[0], "ok")] if good else []
    if bad:
        out.append((bad[0][1], f"fails {bad[0][0]*100:.0f}%"))
    return out


GIF_VF = ("fps=8,scale={w}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=32:stats_mode=diff[p];"
          "[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle")
PREV_CKPT: str | None = None  # --prev-checkpoint: approved model, recorded next to the new one


def _rec(motion: Path, mp4: Path, label: str, checkpoint: str | None) -> None:
    env = dict(os.environ)
    if checkpoint:
        env["CHECKPOINT"] = checkpoint
    subprocess.run([str(PY), str(REPO / "retarget" / "record_clip.py"), str(motion), str(mp4), label, str(MAX_SECONDS)],
                   cwd=REPO, capture_output=True, env=env)


def record(skill: str, trial: str, tag: str, title: str, out_dir: Path) -> tuple[str, str]:
    """Clip of the new model; with an approved model, side by side (left approved, right new)."""
    stem = f"{skill}__{trial}"
    motion = MOTIONS / skill / f"cmu_{trial}.motion"
    mp4 = out_dir / f"{stem}.mp4"
    if PREV_CKPT:
        a, b = out_dir / f"{stem}__prev.mp4", out_dir / f"{stem}__new.mp4"
        _rec(motion, a, f"APPROVED | {title} | {trial}", PREV_CKPT)
        _rec(motion, b, f"NEW | {title} | {trial} | {tag}", None)
        # Same length: the shorter one is padded with its last frame.
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(a), "-i", str(b), "-filter_complex",
                        "[0:v]tpad=stop=-1:stop_mode=clone[l];[1:v]tpad=stop=-1:stop_mode=clone[r];[l][r]hstack=shortest=0[v]",
                        "-map", "[v]", "-t", str(MAX_SECONDS), "-c:v", "libx264", "-pix_fmt", "yuv420p", str(mp4)], check=True)
        a.unlink(missing_ok=True)
        b.unlink(missing_ok=True)
        width = 480
    else:
        _rec(motion, mp4, f"{title} | CMU {trial} | {tag}", None)
        width = 320
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(mp4), "-vf", GIF_VF.format(w=width),
                    str(out_dir / f"{stem}.gif")], check=True)
    return stem, tag


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--eval", type=Path, required=True)
    ap.add_argument("--run-id", required=True)
    ap.add_argument("--label", required=True)
    ap.add_argument("--media-dir", type=Path, required=True)
    ap.add_argument("--prev-eval", type=Path)
    ap.add_argument("--cost", default="—", help="Cost of the run, e.g. '$1.10'")
    ap.add_argument("--notes", default="", help="Free text: what changed in this run")
    ap.add_argument("--prev-checkpoint", help="Approved model: recorded next to the new one for comparison")
    ap.add_argument("--train-status", type=Path, help="safe_train.json of the run (internal evaluation)")
    args = ap.parse_args()
    global PREV_CKPT
    PREV_CKPT = args.prev_checkpoint

    result = json.loads(args.eval.read_text())
    stats = skill_stats(result)
    prev = skill_stats(json.loads(args.prev_eval.read_text())) if args.prev_eval else {}
    cfg = yaml.safe_load((REPO / "configs" / "skills_checklist.yaml").read_text())
    media = args.media_dir / "runs" / args.run_id
    media.mkdir(parents=True, exist_ok=True)

    jobs, items = [], []
    for stage, groups in cfg.items():
        if stage in LATER_STAGES:
            continue
        for group, its in groups.items():
            for it in its:
                items.append((stage, group, it))
                if it["eval"] and it["eval"] in stats:
                    for trial, tag in pick_clips(result, it["eval"]):
                        jobs.append((it["eval"], trial, tag, it["name"]))
    print(f"Recording {len(jobs)} clips...", flush=True)
    with ThreadPoolExecutor(max_workers=int(os.environ.get("WORKERS", 6))) as pool:
        recorded = list(pool.map(lambda j: record(*j, media), jobs))
    by_skill: dict[str, list[tuple[str, str]]] = {}
    for (skill, *_), rec in zip(jobs, recorded):
        by_skill.setdefault(skill, []).append(rec)
    # Compilation to watch it all in one go.
    lst = media / "list.txt"
    lst.write_text("".join(f"file '{s}.mp4'\n" for s, _ in recorded))
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(lst), "-c:v", "libx264",
                    "-pix_fmt", "yuv420p", "-crf", "24", str(media / "compilation.mp4")], check=True)
    lst.unlink()
    for stem, _ in recorded:  # only the GIFs and the compilation stay on the media branch
        (media / f"{stem}.mp4").unlink(missing_ok=True)

    does = sum(1 for s in stats.values() if s["n1"])
    dropped = [k for k, s in stats.items() if not s["n1"] and prev.get(k, {}).get("n1")] if prev else []
    within = [k for k in dropped if stats[k]["rate"] == 1.0 and stats[k]["err_cm"] is not None
              and stats[k]["err_cm"] < MAX_ERR_CM + LOSS_MARGIN_CM]
    lost = [k for k in dropped if k not in within]
    gained = [k for k, s in stats.items() if s["n1"] and not prev.get(k, {}).get("n1")] if prev else []
    # Automatic rejection (2026-12-12): only when the run loses more skills than it gains, or loses a basic one.
    # The old rule (reject on any loss) discarded runs like 2026-12-10-0615: +7 skills, -1.
    lost_basic = [k for k in lost if k in BASIC_SKILLS]
    reject = lost_basic or len(lost) > len(gained)
    why = (f"lost basic skill {', '.join(lost_basic)}" if lost_basic
           else f"lost {len(lost)} ({', '.join(lost)}) and gained {len(gained)}")
    verdict = f"rejected: {why}" if reject else "to review"
    L = [
        f"# Run {args.run_id}: {args.label}",
        "",
        *([f"> ⛔ **Automatically rejected:** {why}. No review needed.", ""] if reject else []),
        f"- **Cost of the run:** {args.cost}",
        f"- **Does it (100% success, error < {MAX_ERR_CM:.0f} cm):** {does} skills measured in MuJoCo, 5 tries per clip"
        + (f" (10 for borderline skills: {', '.join(result['remeasured'])})." if result.get("remeasured") else "."),
        f"- **Compilation of all clips:** [compilacion.mp4]({media_url(args.run_id, 'compilation.mp4')}).",
    ]
    if args.notes:
        L += [f"- **What changed:** {args.notes}"]
    if prev:
        L += [f"- **Gained \"does it\":** {', '.join(gained) or 'none'}", f"- **⚠️ Lost \"does it\":** {', '.join(lost) or 'none'}"]
        if within:
            L += [f"- **Just over the limit (within {LOSS_MARGIN_CM:.0f} cm, not counted as lost):** {', '.join(within)}"]
    if args.train_status and args.train_status.exists():
        st = json.loads(args.train_status.read_text())
        evs = " → ".join(f"{e['score']:.3f}" for e in st.get("evals", []))
        L += [f"- **Internal evaluation during training (success):** {evs}. The best checkpoint is used "
              f"({st.get('best_score', 0):.3f}). Stop: {st.get('stopped')}."]
    L += ["", "The clips are real physics in MuJoCo: the humanoid moves only with its motors, imitating the mocap."
          + (" **Left: approved model · right: new model.**" if PREV_CKPT else ""), ""]

    review_ids = []
    for stage, groups in cfg.items():
        if stage in LATER_STAGES:
            continue
        L += [f"## {STAGES[stage]}", "", "| Skill | Clip | Does it | Success · error | Failures |", "|---|---|---|---|---|"]
        for group, its in groups.items():
            for it in its:
                s = stats.get(it["eval"]) if it["eval"] else None
                if s is None:
                    L.append(f"| {it['name']} | — | ⬜ | no clips yet | |")
                    continue
                review_ids.append(it["id"])
                gifs = "<br>".join(f"![{tag}]({media_url(args.run_id, stem + '.gif')})<br>{tag}" for stem, tag in by_skill.get(it["eval"], []))
                mark = "✅" if s["n1"] else ("🟡" if s["rate"] > 0 else "❌")
                err = f"{s['err_cm']:.1f} cm" if s["err_cm"] is not None else "—"
                L.append(f"| **{it['name']}** | {gifs} | {mark} | {s['rate']*100:.0f}% · {err} | {', '.join(s['fail'])} |")
        L.append("")

    L += [
        "## Your review",
        "",
        "Copy this block into your review (**Review changes** button). Per skill: `score` 1–5, `vs_previous`",
        "(better / same / worse than the left) and `defects`. Leave empty whatever you don't want to grade.",
        "- **Score:** 5 indistinguishable from a person · 4 natural with minor details · 3 visibly artificial ·",
        "  2 robotic or odd · 1 unnatural (≥ 4 = natural).",
        "- **Defects:** `sliding`, `stiff`, `jerky`, `falls`, `unstable_end`, `odd_posture`, `odd_arms`,",
        "  `fails`, `other`. Each triggers a concrete adjustment: see the [review guide](../../../docs/review_guide.md).",
        "- When you submit the review, within ~1 min a bot commit stores your scores in the PR and recomputes the checklist.",
        "- Then: **merge** = this model becomes the official one. **Close without merging** = it is discarded.",
        "",
        "```yaml",
        "naturalness:",
        *[f"  {i}: {{score: , vs_previous: , defects: []}}" for i in review_ids],
        "comments: |",
        "  ",
        "```",
    ]
    out = REPO / "reports" / "runs" / args.run_id
    out.mkdir(parents=True, exist_ok=True)
    (out / "README.md").write_text("\n".join(L) + "\n")
    (out / "metrics.json").write_text(json.dumps({
        "run_id": args.run_id, "label": args.label, "cost": args.cost, "eval_file": str(args.eval.name),
        "verdict": verdict, "lost": lost, "gained": gained, "within_margin": within,
        "skills": {k: {"rate": round(v["rate"], 3), "err_cm": None if v["err_cm"] is None else round(v["err_cm"], 2),
                       "does_it": v["n1"], "fail": v["fail"]} for k, v in sorted(stats.items())},
    }, indent=1, ensure_ascii=False) + "\n")
    print(out / "README.md")


if __name__ == "__main__":
    main()
