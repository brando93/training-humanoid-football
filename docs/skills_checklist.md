# Football player skills checklist

Latest measurement: **Run 2026-11-24-0250 (Phase 3b: tracker fine-tuning on CMU clips)** (2026-12-07), file `reports/runs/2026-11-24-0250/metrics.json`.
**Checked: 12 of 37.** Does it (naturalness not yet scored): 12.

Order: first move like a human, naturally (stage 1), then athletic movement for football (stage 2),
then the ball (stage 3). Checks are computed by `retarget/update_checklist.py`; never edited by hand.

A skill gets ✅ only when it meets **both** columns:
- **Does it:** tracks its clips in MuJoCo with 100% success on every try (at least 5 per clip) and mean position error < 10 cm. Format: success · mean error.
- **Natural:** moves like a real human, measured with physics: no foot sliding, smoothness like the real human's, joint and contact forces in human ranges, and Brandon's visual score. Today your score in each run PR's review counts: ≥ 4/5 = natural. Physical metrics will be added later.
- Later: **on command** (responds to commands) and **robust** (withstands pushes and variations).
- ✅ achieved · 🟡 sometimes · ❌ no · ⬜ not tested yet.

## Stage 1 — Move like a human, naturally

| | Skill | Does it | Natural | On command | Robust | Detail |
|---|---|---|---|---|---|---|
| | **Posture and balance** | | | | | |
| ⬜ | Stand still, relaxed | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| ✅ | Balance on one foot | ✅ 100% · 7.9 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ⬜ | Crouch and stand back up | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| | **Walking** | | | | | |
| ⬜ | Walk forward | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| ✅ | Walk backward | ✅ 100% · 6.6 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Side steps | ✅ 100% · 8.7 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ⬜ | Turn in place | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| ⬜ | Walk while changing direction | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| | **Running** | | | | | |
| ⬜ | Jog | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| 🟡 | Run | 🟡 33% · 10.8 cm | ✅ 4/5 | ⬜ | ⬜ | fails: 104_37 (0/5), 104_48 (0/5); error ≥ 10 cm; scored 2026-11-24 (run 2026-11-24-0250); defects: unstable_end |
| ✅ | Start from standstill | ✅ 100% · 6.0 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Brake to a stop | ✅ 100% · 7.6 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Jumping** | | | | | |
| ✅ | Two-footed jump | ✅ 100% · 9.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Ground** | | | | | |
| ✅ | Get up from the ground | ✅ 100% · 9.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ⬜ | Fall safely and recover | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |

## Stage 2 — Athletic movement for football (no ball)

| | Skill | Does it | Natural | On command | Robust | Detail |
|---|---|---|---|---|---|---|
| | **Speed** | | | | | |
| ⬜ | Sprint | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| 🟡 | Jog into a run | 🟡 50% · 4.7 cm | ✅ 4/5 | ⬜ | ⬜ | fails: 104_01 (0/5); scored 2026-11-24 (run 2026-11-24-0250); defects: unstable_end |
| 🟡 | Run, stop and run again | 🟡 50% · 8.5 cm | ✅ 4/5 | ⬜ | ⬜ | fails: 127_17 (0/5); scored 2026-11-24 (run 2026-11-24-0250); defects: unstable_end |
| | **Agility** | | | | | |
| ✅ | 90° cut while jogging | ✅ 100% · 9.1 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| 🟡 | 90° cut while running | 🟡 100% · 10.4 cm | ✅ 4/5 | ⬜ | ⬜ | error ≥ 10 cm; scored 2026-11-24 (run 2026-11-24-0250); defects: unstable_end |
| ✅ | Turn while running | ✅ 100% · 8.2 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Fast lateral shuffle | ✅ 100% · 8.0 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Jumps** | | | | | |
| 🟡 | Running jump | 🟡 100% · 10.0 cm | ✅ 5/5 | ⬜ | ⬜ | error ≥ 10 cm; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | One-footed hops | ✅ 100% · 7.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ⬜ | Jump to head the ball | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| | **Technique** | | | | | |
| ✅ | Football kick motion (no ball) | ✅ 100% · 6.7 cm | ✅ 4/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250); defects: unstable_end |

## Stage 3 — The ball

| | Skill | Does it | Natural | On command | Robust | Detail |
|---|---|---|---|---|---|---|
| | **Ball physics** | | | | | |
| ⬜ | Ball physics validated (bounce, roll, air, spin) | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| | **Ball basics (B0–B5)** | | | | | |
| ⬜ | Move around the ball without stepping on it or tripping | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Touch with the requested part of the foot | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Step on and control it for 3 s without falling | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | First touch: ball ends < 1 m away | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Push with short touches (direction < 15°) | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Kick a still ball (direction < 10°, speed ±15%) | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| | **Play (B6–B9)** | | | | | |
| ⬜ | Dribble 20 m walking and jogging | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Receive and pass (< 1 m from target) | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Shot on goal with the requested power | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Full play: dribble, control, shoot | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
