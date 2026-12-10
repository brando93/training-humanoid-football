"""Daily watchdog for the autonomous loop (run by .github/workflows/watchdog.yml; also works on the Mac).

Reviews the last 24 h and writes a comment on the issue "Daily training status".
If something is broken, the comment starts with 🚨 and mentions Brandon so he gets notified.
Checks:
  1. Scheduled workflows that failed.
  2. Was there a run today? If not, why (PR awaiting review, no capacity, cost guard).
  3. A launched run with no result (the instance died).
  4. Consecutive rejected runs from the same model: once every recipe was tried, a new idea is needed.
  5. Monthly spend against the $50 cap.
  6. A run PR awaiting review for more than 3 days.
  7. Stage gate: when every measurable skill of a stage is checked, says the next stage can start
     (moving to the next stage needs Brandon's approval: rule 1 in CLAUDE.md).
Usage: python scripts/ci/watchdog.py [--dry-run]   (needs gh and aws with credentials)
"""
from __future__ import annotations

import datetime as dt
import json
import subprocess
import sys
from pathlib import Path

import yaml

BUCKET = "s3://humanoid-artifacts-611606529792"
REPO = Path(__file__).resolve().parents[2]
ISSUE_TITLE = "Daily training status"
OLD_ISSUE_TITLE = "Estado diario del entrenamiento"  # renamed in place if it still exists
BUDGET = 50.0
AWS = ["aws"] + ([] if "--ci" in sys.argv else ["--profile", "humanoid"])


def sh(cmd: list[str]) -> str:
    r = subprocess.run(cmd, capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def s3_text(key: str) -> str:
    return sh(AWS + ["s3", "cp", f"{BUCKET}/{key}", "-"])


def run_ids() -> list[str]:
    out = sh(AWS + ["s3", "ls", f"{BUCKET}/reports/runs/"])
    return sorted(line.split()[-1].rstrip("/") for line in out.splitlines() if "PRE" in line)


def markers(run_id: str) -> set[str]:
    out = sh(AWS + ["s3", "ls", f"{BUCKET}/reports/runs/{run_id}/"])
    return {line.split()[-1].rstrip("/") for line in out.splitlines() if line.strip()}


def main() -> None:
    now = dt.datetime.now(dt.timezone.utc)
    today = now.strftime("%Y-%m-%d")
    alerts: list[str] = []
    info: list[str] = []

    # 1. Scheduled workflows that failed in the last 24 h.
    runs = json.loads(sh(["gh", "run", "list", "--limit", "60", "--json",
                          "name,event,conclusion,createdAt,url,status"]) or "[]")
    recent = [r for r in runs if r["createdAt"] >= (now - dt.timedelta(hours=24)).isoformat()[:19]]
    for r in recent:
        if r["event"] in ("schedule", "workflow_dispatch") and r["conclusion"] in ("failure", "timed_out", "cancelled"):
            alerts.append(f"`{r['name']}` failed ({r['createdAt'][:16]} UTC): {r['url']}")

    # 2-4. GPU runs.
    ids = [i for i in run_ids() if not i.endswith("-base")]
    def started(i: str) -> dt.datetime:
        return dt.datetime.strptime(i, "%Y-%m-%d-%H%M").replace(tzinfo=dt.timezone.utc)
    todays = [i for i in ids if now - started(i) < dt.timedelta(hours=26)]
    open_prs = json.loads(sh(["gh", "pr", "list", "--state", "open", "--json", "number,headRefName,createdAt,url"]) or "[]")
    run_prs = [p for p in open_prs if p["headRefName"].startswith("run/") and not p["headRefName"].endswith("-base")]
    if run_prs:
        p = run_prs[0]
        days = (now - dt.datetime.fromisoformat(p["createdAt"].replace("Z", "+00:00"))).days
        info.append(f"Run awaiting your review: {p['url']} ({days} days old). No training while it is open.")
        if days >= 3:
            alerts.append(f"Run PR {p['url']} has awaited review for {days} days: training is paused.")
    elif not todays:
        blocked = sh(AWS + ["ssm", "get-parameter", "--name", "/humanoid/guard/blocked", "--query", "Parameter.Value",
                            "--output", "text", "--region", "us-east-1"])
        why = f"cost guard active ({blocked})" if blocked else "probably no spot capacity (see daily-train)"
        alerts.append(f"No training run in the last ~24 h: {why}.")
    for rid in todays[-2:]:
        m = markers(rid)
        recipe = s3_text(f"reports/runs/{rid}/RECIPE").split("|")[0] or "—"
        st = json.loads(s3_text(f"reports/runs/{rid}/safe_train.json") or "{}")
        score = f"{st.get('start_score', 0):.4f} → best {st.get('best_score', 0):.4f}" if st.get("start_score") else "—"
        if "DONE" in m:
            outcome = "measured, PR open or about to open"
        elif "TRAINED" in m:
            outcome = "improved; waiting for the MuJoCo measurement"
        elif "NO_IMPROVEMENT" in m:
            outcome = "no improvement (rejected automatically, no extra cost)"
        else:
            if now - started(rid) > dt.timedelta(hours=2):
                alerts.append(f"Run {rid} left no result (did the instance crash or get reclaimed by AWS?). Log: `logs/runs/{rid}.log`.")
            outcome = "no result yet"
        info.append(f"Run {rid}: recipe `{recipe}`, internal score {score}: {outcome}.")

    # 4. Consecutive rejections with the same model and set (train-3b.sh writes the RECIPE markers).
    approved = json.loads(s3_text("checkpoints/3b/approved.json") or "{}").get("run_id", "nvidia")
    n_recipes = len(yaml.safe_load((REPO / "configs/recipes.yaml").read_text())["recipes"]) \
        if (REPO / "configs/recipes.yaml").exists() else 1
    streak = 0
    for rid in reversed(ids[-12:]):
        r = s3_text(f"reports/runs/{rid}/RECIPE")
        if not r or f"|{approved}|" not in f"{r}|":
            continue
        if "NO_IMPROVEMENT" in markers(rid):
            streak += 1
        else:
            break
    if streak >= n_recipes:
        alerts.append(f"{streak} consecutive runs without improvement from model {approved}: every recipe has been tried. "
                      "A new idea is needed (Claude: propose the next change in a PR).")
    elif streak:
        info.append(f"Consecutive rejections from model {approved}: {streak} of {n_recipes} recipes tried.")

    # 5. Monthly spend.
    led = json.loads(s3_text("guard/ledger.json") or "{}").get("summary", {})
    bill = float(led.get("bill_month_usd") or 0)
    info.append(f"Spend this month: ${bill:.2f} of ${BUDGET:.0f} (GPU today ${float(led.get('gpu_today_usd') or 0):.2f}).")
    if bill >= 0.8 * BUDGET:
        alerts.append(f"Spend this month is ${bill:.2f}, over 80% of the ${BUDGET:.0f} cap.")

    # 7. Stage gate (from the computed checklist, never by hand).
    hist = json.loads((REPO / "docs/checklist_history.json").read_text())
    stages = yaml.safe_load((REPO / "configs/skills_checklist.yaml").read_text())
    total = 0
    for stage, groups in stages.items():
        skills = [s for g in groups.values() for s in g]
        measurable = [s for s in skills if s.get("eval")]
        done = [s for s in measurable if hist.get(s["id"], {}).get("check_first")]
        total += len(done)
        info.append(f"{stage}: {len(done)} of {len(measurable)} measurable skills checked ({len(skills)} in total).")
        if measurable and len(done) == len(measurable):
            info.append(f"✅ {stage}: every measurable skill is checked. Moving to the next stage needs "
                        "your approval (rule 1): comment \"approve next stage\" here.")
        if len(done) < len(measurable):
            break  # the next stage is not looked at until this one is mastered

    head = f"🚨 @brando93 {len(alerts)} problem(s)" if alerts else "✅ All working"
    body = "\n".join([f"### {head} ({today})", "", *[f"- 🚨 {a}" for a in alerts], *[f"- {i}" for i in info]])
    print(body)
    if "--dry-run" in sys.argv:
        return
    num = sh(["gh", "issue", "list", "--state", "open", "--search", f"in:title \"{ISSUE_TITLE}\"",
              "--json", "number", "--jq", ".[0].number"])
    if not num:
        num = sh(["gh", "issue", "list", "--state", "open", "--search", f"in:title \"{OLD_ISSUE_TITLE}\"",
                  "--json", "number", "--jq", ".[0].number"])
        if num:
            sh(["gh", "issue", "edit", num, "--title", ISSUE_TITLE])
    if not num:
        url = sh(["gh", "issue", "create", "--title", ISSUE_TITLE, "--body",
                  "One comment per day from the watchdog (`.github/workflows/watchdog.yml`). "
                  "If something breaks, the comment starts with 🚨 and mentions you."])
        num = url.rstrip("/").split("/")[-1]
    subprocess.run(["gh", "issue", "comment", num, "--body", body], check=True)
    # No red workflow on alerts: the 🚨 comment that mentions you is the notification. A red watchdog only
    # duplicated the failure email of the workflow it reports on.


if __name__ == "__main__":
    main()
