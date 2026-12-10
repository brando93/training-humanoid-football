# Reviewing a training run

Every training run arrives as a PR with one clip per skill: **left = approved model,
right = new model**. Your review does not grade individual actions: it corrects the rules the model is
trained with (data and reward) and decides which model becomes the official one.

## What to write per skill
```yaml
naturalness:
  arrancar: {score: 3, vs_previous: better, defects: [unstable_end]}
```
- **score (1–5):** absolute naturalness. 5 indistinguishable from a person · 4 natural with minor details ·
  3 visibly artificial · 2 robotic or odd · 1 unnatural. **≥ 4 counts as "natural"** in the checklist.
- **vs_previous:** `better`, `same` or `worse` than the approved model (left). This is the most reliable signal:
  comparing is easier than grading in absolute terms.
- **defects:** tags for what looks wrong (several allowed). Leave empty whatever you don't want to grade.
- **comments:** optional free text at the top level.

The parser still accepts the older Spanish keys (`naturalidad`, `nota`, `vs_anterior`, `defectos`).

## Tags and the adjustment they trigger
| Tag | What you see | What gets adjusted |
|---|---|---|
| `sliding` | Feet slide while planted | Penalize contact sliding; check the clip's contacts |
| `stiff` | Robotic, not fluid, stiff arms or torso | More weight on tracking rotations; less penalty on amplitude |
| `jerky` | Jerks, spasmodic motion | More weight on action smoothness; check clip noise |
| `falls` | Loses balance or falls | Clip (is it physically possible?), termination, balance training |
| `unstable_end` | About to fall when the clip ends | Trim or extend the end of the clip so it ends in a stable pose |
| `odd_posture` | Angles or poses a person wouldn't make | Retargeting (inverse kinematics) and joint limits |
| `odd_arms` | Arms out of place | Arm weights in retargeting and reward |
| `fails` | Does not complete the motion | Data: replace or fix the clip |
| `other` | Something else | Explain it in `comments` |

## Decision
- **Merge:** the new model becomes the approved one and the next run starts from it.
- **Close without merging:** it is discarded; the next run starts from the approved model again.

Before reaching you, a run has already passed three automatic filters:
1. **No improvement on the internal evaluation:** it is not measured or recorded, and no PR is opened.
2. **Gets worse during training:** it stops by itself and keeps its best checkpoint.
3. **Loses a skill the approved model could already do:** it arrives marked **⛔ rejected** and closed. No review needed.
