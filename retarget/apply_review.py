"""Reads Brandon's review on a run PR (YAML block with `naturalness:`) and stores it.

Writes:
  reports/runs/<run_id>/review.json   the review of that run
  docs/naturalness_reviews.json       the latest score per skill (used by update_checklist.py: >= 4 = natural)

The older Spanish keys (naturalidad / nota / vs_anterior / defectos / comentarios) are still accepted.

Usage (with gh authenticated, or GH_TOKEN in Actions):
  python retarget/apply_review.py --pr 3 [--reviewer brando93]
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[1]
AGG = REPO / "docs" / "naturalness_reviews.json"
BLOCK = re.compile(r"```ya?ml\s*\n(.*?)```", re.S)
TOP_KEYS = ("naturalness", "naturalidad")
# Defect tags: each maps to a concrete adjustment (docs/review_guide.md).
DEFECTS = {"sliding", "stiff", "jerky", "falls", "unstable_end", "odd_posture", "odd_arms", "fails", "other"}
LEGACY_DEFECTS = {"patina": "sliding", "rigido": "stiff", "brusco": "jerky", "se_cae": "falls",
                  "final_inestable": "unstable_end", "postura_rara": "odd_posture", "brazos_raros": "odd_arms",
                  "falla": "fails", "otro": "other"}
VS = {"better", "same", "worse"}
LEGACY_VS = {"mejor": "better", "igual": "same", "peor": "worse"}


def gh(path: str) -> list | dict:
    return json.loads(subprocess.run(["gh", "api", "--paginate", path], check=True, capture_output=True, text=True).stdout)


def top(data: dict) -> dict | None:
    for k in TOP_KEYS:
        if k in data:
            return data[k] or {}
    return None


def find_review(pr: int, reviewer: str) -> tuple[dict, str, str] | None:
    """The reviewer's latest `naturalness:` block, in the PR's reviews or comments."""
    texts = []
    for r in gh(f"repos/{{owner}}/{{repo}}/pulls/{pr}/reviews"):
        if r["user"]["login"] == reviewer and r.get("body"):
            texts.append((r["submitted_at"], r["body"], r["html_url"]))
    for c in gh(f"repos/{{owner}}/{{repo}}/issues/{pr}/comments"):
        if c["user"]["login"] == reviewer:
            texts.append((c["created_at"], c["body"], c["html_url"]))
    for when, body, url in sorted(texts, reverse=True):
        # With or without ```yaml: fenced blocks first; if none, the whole body (from the top key).
        chunks = [m.group(1) for m in BLOCK.finditer(body)]
        if not chunks:
            for k in TOP_KEYS:
                if f"{k}:" in body:
                    chunks = [body[body.index(f"{k}:"):]]
                    break
        for chunk in chunks:
            try:
                data = yaml.safe_load(chunk) or {}
            except yaml.YAMLError:
                continue
            if isinstance(data, dict) and top(data) is not None:
                return data, when, url
    return None


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--pr", type=int, required=True)
    ap.add_argument("--reviewer", default="brando93")
    args = ap.parse_args()
    branch = gh(f"repos/{{owner}}/{{repo}}/pulls/{args.pr}")["head"]["ref"]
    if not branch.startswith("run/"):
        raise SystemExit(f"PR {args.pr} is not a training run (branch {branch}).")
    run_id = branch.removeprefix("run/")
    found = find_review(args.pr, args.reviewer)
    if not found:
        raise SystemExit("No `naturalness:` block from the reviewer yet.")
    data, when, url = found
    scores, detail = {}, {}
    for k, v in (top(data) or {}).items():
        entry = v if isinstance(v, dict) else {"score": v}  # short form (score only) or full form
        score = entry.get("score", entry.get("nota"))
        vs = entry.get("vs_previous", entry.get("vs_anterior"))
        vs = LEGACY_VS.get(vs, vs) if vs else vs
        defects = [str(d).strip() for d in (entry.get("defects", entry.get("defectos")) or [])]
        defects = [LEGACY_DEFECTS.get(d, d) for d in defects]
        if score in (None, "") and not vs and not defects:
            continue
        if score not in (None, ""):
            score = int(score)
            if not 1 <= score <= 5:
                raise SystemExit(f"Score out of range for {k}: {score} (must be 1-5)")
            scores[k] = score
        if vs and vs not in VS:
            raise SystemExit(f"vs_previous for {k} must be better, same or worse (not '{vs}')")
        bad = [d for d in defects if d not in DEFECTS]
        if bad:
            raise SystemExit(f"Unknown tags for {k}: {bad}. Valid: {sorted(DEFECTS)}")
        detail[k] = {"score": scores.get(k), "vs_previous": vs, "defects": defects}
    comments = data.get("comments", data.get("comentarios")) or ""
    review = {"run_id": run_id, "pr": args.pr, "reviewer": args.reviewer, "date": when[:10], "url": url,
              "naturalness": scores, "detail": detail, "comments": comments.strip()}
    out = REPO / "reports" / "runs" / run_id
    out.mkdir(parents=True, exist_ok=True)
    (out / "review.json").write_text(json.dumps(review, indent=1, ensure_ascii=False) + "\n")
    agg = json.loads(AGG.read_text()) if AGG.exists() else {}
    for k, d in detail.items():
        prev = agg.get(k, {})
        agg[k] = {"score": d["score"] if d["score"] is not None else prev.get("score"), "vs_previous": d["vs_previous"],
                  "defects": d["defects"], "run_id": run_id, "date": review["date"], "pr": args.pr}
        if agg[k]["score"] is None:
            agg.pop(k)
    AGG.write_text(json.dumps(dict(sorted(agg.items())), indent=1, ensure_ascii=False) + "\n")
    print(f"{len(detail)} skills reviewed by {args.reviewer} in {run_id}: {detail}")


if __name__ == "__main__":
    main()
