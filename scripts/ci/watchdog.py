"""Vigilante diario del ciclo autónomo (lo corre .github/workflows/watchdog.yml; también sirve en la Mac).

Revisa lo que pasó en las últimas 24 h y escribe un comentario en el issue "Estado diario del entrenamiento".
Si algo está roto, el comentario empieza con 🚨 y menciona a Brandon para que le llegue la notificación.
Chequeos:
  1. Workflows programados que fallaron.
  2. ¿Hubo corrida hoy? Si no, por qué (PR esperando review, sin capacidad, freno de costos).
  3. Corrida lanzada sin resultado (se cayó la instancia).
  4. Corridas rechazadas seguidas con el mismo modelo: si ya se probaron todas las recetas, hace falta otra idea.
  5. Gasto del mes contra el tope de $50.
  6. PR de corrida esperando review hace más de 3 días.
  7. Puerta de etapa: si todas las habilidades medibles de una etapa tienen "lo hace", avisa que se puede pasar
     a la siguiente (pasar de etapa lo aprueba Brandon: regla 1 de CLAUDE.md).
Uso: python scripts/ci/watchdog.py [--dry-run]   (necesita gh y aws con credenciales)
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
ISSUE_TITLE = "Estado diario del entrenamiento"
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

    # 1. Workflows programados que fallaron en las últimas 24 h.
    runs = json.loads(sh(["gh", "run", "list", "--limit", "60", "--json",
                          "name,event,conclusion,createdAt,url,status"]) or "[]")
    recent = [r for r in runs if r["createdAt"] >= (now - dt.timedelta(hours=24)).isoformat()[:19]]
    for r in recent:
        if r["event"] in ("schedule", "workflow_dispatch") and r["conclusion"] in ("failure", "timed_out", "cancelled"):
            alerts.append(f"Falló `{r['name']}` ({r['createdAt'][:16]} UTC): {r['url']}")

    # 2-4. Corridas de GPU.
    ids = [i for i in run_ids() if not i.endswith("-base")]
    def started(i: str) -> dt.datetime:
        return dt.datetime.strptime(i, "%Y-%m-%d-%H%M").replace(tzinfo=dt.timezone.utc)
    todays = [i for i in ids if now - started(i) < dt.timedelta(hours=26)]
    open_prs = json.loads(sh(["gh", "pr", "list", "--state", "open", "--json", "number,headRefName,createdAt,url"]) or "[]")
    run_prs = [p for p in open_prs if p["headRefName"].startswith("run/") and not p["headRefName"].endswith("-base")]
    if run_prs:
        p = run_prs[0]
        days = (now - dt.datetime.fromisoformat(p["createdAt"].replace("Z", "+00:00"))).days
        info.append(f"Corrida esperando tu review: {p['url']} (hace {days} días). Mientras esté abierta no se entrena.")
        if days >= 3:
            alerts.append(f"El PR de corrida {p['url']} espera review hace {days} días: el entrenamiento está parado.")
    elif not todays:
        blocked = sh(AWS + ["ssm", "get-parameter", "--name", "/humanoid/guard/blocked", "--query", "Parameter.Value",
                            "--output", "text", "--region", "us-east-1"])
        why = f"freno de costos activo ({blocked})" if blocked else "probablemente sin capacidad spot (ver daily-train)"
        alerts.append(f"No hubo corrida de entrenamiento en las últimas ~24 h: {why}.")
    for rid in todays[-2:]:
        m = markers(rid)
        recipe = s3_text(f"reports/runs/{rid}/RECIPE").split("|")[0] or "—"
        st = json.loads(s3_text(f"reports/runs/{rid}/safe_train.json") or "{}")
        score = f"{st.get('start_score', 0):.4f} → mejor {st.get('best_score', 0):.4f}" if st.get("start_score") else "—"
        if "DONE" in m:
            outcome = "medida, PR abierto o por abrir"
        elif "TRAINED" in m:
            outcome = "mejoró; esperando la medición en MuJoCo"
        elif "NO_IMPROVEMENT" in m:
            outcome = "sin mejora (rechazada sola, sin costo extra)"
        else:
            if now - started(rid) > dt.timedelta(hours=2):
                alerts.append(f"La corrida {rid} no dejó resultado (¿la instancia se cayó o la reclamó AWS?). Log: `logs/runs/{rid}.log`.")
            outcome = "sin resultado todavía"
        info.append(f"Corrida {rid}: receta `{recipe}`, puntaje interno {score}: {outcome}.")

    # 4. Rechazos seguidos con el mismo modelo y set (las marcas RECIPE las escribe train-3b.sh).
    approved = json.loads(s3_text("checkpoints/3b/approved.json") or "{}").get("run_id", "nvidia")
    n_recipes = len(yaml.safe_load((REPO / "configs/recipes.yaml").read_text())["recetas"]) \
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
        alerts.append(f"{streak} corridas seguidas sin mejora con el modelo {approved}: ya se probaron todas las recetas. "
                      "Hace falta una idea nueva (Claude: proponer el siguiente cambio en un PR).")
    elif streak:
        info.append(f"Rechazos seguidos con el modelo {approved}: {streak} de {n_recipes} recetas probadas.")

    # 5. Gasto del mes.
    led = json.loads(s3_text("guard/ledger.json") or "{}").get("summary", {})
    bill = float(led.get("bill_month_usd") or 0)
    info.append(f"Gasto del mes: ${bill:.2f} de ${BUDGET:.0f} (GPU hoy ${float(led.get('gpu_today_usd') or 0):.2f}).")
    if bill >= 0.8 * BUDGET:
        alerts.append(f"El gasto del mes va en ${bill:.2f}, más del 80 % del tope de ${BUDGET:.0f}.")

    # 7. Puerta de etapa (desde el checklist calculado, no a mano).
    hist = json.loads((REPO / "docs/checklist_history.json").read_text())
    stages = yaml.safe_load((REPO / "configs/skills_checklist.yaml").read_text())
    total = 0
    for stage, groups in stages.items():
        skills = [s for g in groups.values() for s in g]
        measurable = [s for s in skills if s.get("eval")]
        done = [s for s in measurable if hist.get(s["id"], {}).get("check_first")]
        total += len(done)
        info.append(f"{stage}: {len(done)} de {len(measurable)} habilidades medibles con check ({len(skills)} en total).")
        if measurable and len(done) == len(measurable):
            info.append(f"✅ {stage}: todas las habilidades medibles tienen check. Para pasar a la siguiente etapa hace "
                        "falta tu aprobación (regla 1): comenta \"apruebo la siguiente etapa\" aquí.")
        if len(done) < len(measurable):
            break  # no se mira la etapa siguiente sin dominar esta

    head = f"🚨 @brando93 hay {len(alerts)} problema(s)" if alerts else "✅ Todo funcionando"
    body = "\n".join([f"### {head} ({today})", "", *[f"- 🚨 {a}" for a in alerts], *[f"- {i}" for i in info]])
    print(body)
    if "--dry-run" in sys.argv:
        return
    num = sh(["gh", "issue", "list", "--state", "open", "--search", f"in:title \"{ISSUE_TITLE}\"",
              "--json", "number", "--jq", ".[0].number"])
    if not num:
        url = sh(["gh", "issue", "create", "--title", ISSUE_TITLE, "--body",
                  "Un comentario por día del vigilante (`.github/workflows/watchdog.yml`). "
                  "Si algo se rompe, el comentario empieza con 🚨 y te menciona."])
        num = url.rstrip("/").split("/")[-1]
    subprocess.run(["gh", "issue", "comment", num, "--body", body], check=True)
    if alerts:
        sys.exit(1)  # el workflow queda en rojo: también llega el correo de GitHub por fallo


if __name__ == "__main__":
    main()
