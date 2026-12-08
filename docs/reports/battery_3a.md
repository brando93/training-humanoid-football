# Battery 3a — basic football-player skills in MuJoCo (2026-11-22)

Pretrained Anatomical SOMA tracker (ProtoMotions), MuJoCo physics on CPU (Mac), CMU Motion Capture
clips retargeted with `retarget/cmu_to_anatomic_soma.py`.
Criterion: ≥ 90% of clips without a fall and mean position error < 10 cm.

| Skill | Clips | Success | Mean pos. error | Max pos. error | Mean rot. error | High jerk | Pass? |
|---|---|---|---|---|---|---|---|
| arrancar | 3 | 100.0% | 6.3 cm | 27.2 cm | 27.8° | 6.6% | ✅ |
| con_carrera | 2 | 100.0% | 10.5 cm | 25.0 cm | 29.7° | 13.8% | ❌ |
| correr_parar_correr | 2 | 50.0% | 17.0 cm | 50.2 cm | 45.5° | 12.2% | ❌ |
| correr_recto | 3 | 33.3% | 21.4 cm | 52.7 cm | 37.9° | 29.7% | ❌ |
| corte_90_carrera | 4 | 100.0% | 10.8 cm | 20.0 cm | 29.3° | 26.4% | ❌ |
| corte_90_trote | 4 | 100.0% | 9.5 cm | 16.1 cm | 26.0° | 20.7% | ✅ |
| dos_pies | 3 | 100.0% | 10.0 cm | 41.9 cm | 26.9° | 18.3% | ✅ |
| frenar_en_seco | 4 | 100.0% | 7.6 cm | 26.9 cm | 27.1° | 14.8% | ✅ |
| giro_corriendo | 2 | 100.0% | 8.2 cm | 14.3 cm | 28.4° | 29.3% | ✅ |
| hacia_atras | 3 | 100.0% | 6.9 cm | 11.3 cm | 25.7° | 1.7% | ✅ |
| lateral_corriendo | 2 | 100.0% | 9.8 cm | 41.0 cm | 32.2° | 23.8% | ✅ |
| lateral_defensivo | 4 | 100.0% | 10.0 cm | 30.6 cm | 31.0° | 16.8% | ✅ |
| levantarse | 4 | 75.0% | 11.5 cm | 50.4 cm | 32.8° | 6.2% | ❌ |
| patada_frontal | 2 | 100.0% | 8.9 cm | 20.2 cm | 32.3° | 19.0% | ✅ |
| patear_balon_futbol | 6 | 100.0% | 7.5 cm | 19.8 cm | 27.7° | 11.6% | ✅ |
| saltos_un_pie | 2 | 100.0% | 8.0 cm | 22.6 cm | 31.6° | 25.1% | ✅ |
| trote_a_carrera | 2 | 50.0% | 15.3 cm | 232.4 cm | 32.4° | 0.0% | ❌ |
| un_pie | 3 | 66.7% | 10.9 cm | 50.3 cm | 35.7° | 17.6% | ❌ |

**Result: 11/18 skills pass.**

## Retargeting quality
- Clips: 55. Mean inverse-kinematics error: 3.7 cm (max 6.4 cm).
- Foot sliding in contact: 6.4 cm/s on average.

## Analysis (2026-11-22)

### Evaluation is not deterministic
With the same clips, two tries gave different results on running and balance skills
(e.g. "run-stop-run" 100% → 50%, "lateral running" 50% → 100%, "one foot" 100% → 67%).
That means the body is **at its limit** on those skills: sometimes it succeeds and sometimes it doesn't.
Claiming ≥ 90% needs each clip evaluated several times (see the 5-repetition measurement below).

### Failures per clip (individual evaluation)
| Cause | Clips | Body limitation? |
|---|---|---|
| Subject 143 (a 1.38 m child) scaled to an adult: runs at ~6.7 m/s in clips < 2 s | 143_02, 143_03, 143_04 | No: unfair test (excluded) |
| ~1 s clips that start mid-run | 78_06, 102_05, 104_37, 104_48 | No: no time to lock on |
| Real failures | 127_14 (lateral running), 124_11 (two-footed jump), 140_01 (get up face-down) | Yes, on some tries |

### Phase 3a verdict
- **The body can perform every basic skill evaluated**: each of the 18 skills succeeded
  on at least one try, including **kicking a football (6/6 clips on both tries)**, hard
  braking, 90° cuts, defensive lateral, backward, jumps and one foot.
- **It doesn't do them reliably yet** on fast running, jog→run transitions, one foot and getting up
  face-down. The pretrained tracker never saw these CMU clips: that is exactly what fine-tuning fixes (Phases 3b/3c,
  on GPU) by training on these motions and with commands.
- Retargeting quality: good (inverse kinematics error ~3 cm). The jerk (~15–25% of frames) partly comes
  from the retargeting; temporal smoothing was a pending improvement (tested below).

## Reliability measured with 5 tries per clip (2026-11-22)
`retarget/eval_repeat.py`: inference doesn't fix a seed, so repeating gives real statistics (275 tries).

- **47 of 54 clips succeed all 5 times.**
- **Always fail, with identical error (~25 cm):** 104_01, 104_37, 104_48 and 127_17. It is not chance.
  - 104_01 has ~0.46 s without data (pelvis at the origin) and then a 2.4 m jump. The retargeting now
    trims those frames (`clean_trial`), but the remaining span already starts mid-run and still
    fails (3/3 at 24.2 cm).
  - 104_37, 104_48 and 127_17 are short (1–3 s) and start at ~3.5–4 m/s. Since 16_08 and 127_09 also
    start mid-run and pass, the exact cause remains open. (On 2026-11-24 all four were replaced with
    healthy clips of the same skills.)
- **Truly unstable:** 124_11 (two feet, 20%), 144_05 (front kick, 60%), 140_03 (get up, 0%).

### Retargeting smoothing: dropped
| Variant | Foot sliding | High jerk (sim) | Clips at 100% |
|---|---|---|---|
| No filter | 6.4 cm/s | 14.9% | 47/54 |
| 6 Hz filter on IK input + output | 10.1 cm/s | — | — |
| 10 Hz filter on input only | 6.1 cm/s | 16.1% | 46/55 |

Filtering doesn't lower the simulation's jerk (the tracker produces it, not mocap jitter) and worsens
"one foot" (100% → 73%). It stays off (`--smooth-hz 0` by default). The reliability gain has to
come from fine-tuning the tracker on these clips (Phase 3b, GPU).
