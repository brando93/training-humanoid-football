# Football player skills checklist

Latest measurement: **Phase 3b: tracker fine-tuning on CMU clips** (2026-12-16), file `reports/runs/2026-12-16-0743/metrics.json`.
**Checked: 12 of 47.** Does it (naturalness not yet scored): 18.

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
| 🟡 | Stand still, relaxed | ✅ 100% · 6.1 cm | ⏳ no score | ⬜ | ⬜ | does it; your naturalness score is missing |
| ✅ | Balance on one foot | ✅ 100% · 8.1 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| 🟡 | Crouch and stand back up | 🟡 75% · 7.0 cm | ⏳ no score | ⬜ | ⬜ | fails: 23_14 (0/5) |
| | **Walking** | | | | | |
| 🟡 | Walk forward | 🟡 75% · 7.0 cm | ✅ 4/5 | ⬜ | ⬜ | fails: 16_15 (0/5); scored 2026-12-12 (run 2026-12-11-0802) |
| ✅ | Walk backward | ✅ 100% · 6.3 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Side steps | ✅ 100% · 8.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| 🟡 | Turn in place | ✅ 100% · 7.0 cm | ⏳ no score | ⬜ | ⬜ | does it; your naturalness score is missing |
| ✅ | Walk while changing direction | ✅ 100% · 5.8 cm | ✅ 4/5 | ⬜ | ⬜ | checked since 2026-12-12; scored 2026-12-12 (run 2026-12-08-0459) |
| | **Running** | | | | | |
| 🟡 | Jog | 🟡 100% · 11.7 cm | ⏳ no score | ⬜ | ⬜ | error ≥ 10 cm |
| 🟡 | Run | 🟡 100% · 10.3 cm | ❌ 3/5 | ⬜ | ⬜ | error ≥ 10 cm; scored 2026-12-12 (run 2026-12-11-0802); defects: odd_arms |
| ✅ | Start from standstill | ✅ 100% · 6.4 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Brake to a stop | ✅ 100% · 7.4 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Jumping** | | | | | |
| ✅ | Two-footed jump | ✅ 100% · 9.5 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Ground** | | | | | |
| ✅ | Get up from the ground | ✅ 100% · 9.7 cm | ✅ 4/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-12-12 (run 2026-12-11-0802) |
| 🟡 | Fall safely and recover | 🟡 50% · 15.5 cm | ⏳ no score | ⬜ | ⬜ | fails: 127_23 (0/5), 90_16 (0/5); error ≥ 10 cm |

## Stage 2 — Athletic movement for football (no ball)

| | Skill | Does it | Natural | On command | Robust | Detail |
|---|---|---|---|---|---|---|
| | **Speed** | | | | | |
| ⬜ | Sprint | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| 🟡 | Jog into a run | ✅ 100% · 5.8 cm | ❌ 3/5 | ⬜ | ⬜ | ⚠️ lost the check on 2026-12-16; scored 2026-12-12 (run 2026-12-11-0802); defects: odd_arms |
| 🟡 | Run, stop and run again | ✅ 100% · 6.9 cm | ❌ 3/5 | ⬜ | ⬜ | ⚠️ lost the check on 2026-12-16; scored 2026-12-12 (run 2026-12-08-0459); defects: odd_arms |
| | **Agility** | | | | | |
| ✅ | 90° cut while jogging | ✅ 100% · 8.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| 🟡 | 90° cut while running | 🟡 100% · 10.7 cm | ❌ 3/5 | ⬜ | ⬜ | error ≥ 10 cm; scored 2026-12-12 (run 2026-12-08-0459); defects: stiff |
| ✅ | Turn while running | ✅ 100% · 8.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| ✅ | Fast lateral shuffle | ✅ 100% · 8.1 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| | **Jumps** | | | | | |
| 🟡 | Running jump | 🟡 100% · 10.2 cm | ❌ 3/5 | ⬜ | ⬜ | ⚠️ lost the check on 2026-12-16; error ≥ 10 cm; scored 2026-12-12 (run 2026-12-11-0802); defects: stiff |
| ✅ | One-footed hops | ✅ 100% · 7.8 cm | ✅ 5/5 | ⬜ | ⬜ | checked since 2026-11-23; scored 2026-11-24 (run 2026-11-24-0250) |
| 🟡 | Jump to head the ball | ✅ 100% · 8.9 cm | ❌ 3/5 | ⬜ | ⬜ | scored 2026-12-12 (run 2026-12-08-0459); defects: stiff |
| | **Technique** | | | | | |
| 🟡 | Football kick motion (no ball) | ✅ 100% · 6.5 cm | ❌ 3/5 | ⬜ | ⬜ | ⚠️ lost the check on 2026-12-16; scored 2026-12-12 (run 2026-12-11-0802); defects: stiff |
| | **Body and arms** | | | | | |
| ⬜ | Natural arm swing while running | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| ⬜ | Shielding stance: low, wide base, back to the play, arms out | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |
| ⬜ | Arm fend-off motion (no opponent) | ⬜ untested | ⬜ | ⬜ | ⬜ | No clips yet |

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

## Stage 4 — Physical duels (1 vs 1, needs an opponent)

| | Skill | Does it | Natural | On command | Robust | Detail |
|---|---|---|---|---|---|---|
| | **Shielding the ball** | | | | | |
| ⬜ | Shield a ball on the ground: keep the body between ball and opponent for 3 s | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Shield while turning to follow the opponent around the ball | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| | **Arm duels** | | | | | |
| ⬜ | Fend off an opponent with the arm without falling | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Push an opponent (shoulder or arm) and keep balance | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Hold an opponent's arm or shirt | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Pull an opponent back | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
| ⬜ | Absorb a push or hold from the opponent and stay on the feet | ⬜ untested | ⬜ | ⬜ | ⬜ | Waiting for its stage |
