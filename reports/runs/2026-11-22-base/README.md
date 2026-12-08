# Run 2026-11-22-base: Pretrained NVIDIA tracker, no fine-tuning (starting point)

- **Cost of the run:** $0 (measured on the Mac)
- **Does it (100% success, error < 10 cm):** 9 skills measured in MuJoCo, 5 tries per clip.
- **Compilation of all clips:** [compilacion.mp4](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/compilacion.mp4?raw=true).
- **What changed:** First review: starting point before training. Retargeted CMU data, no fine-tuning.

The clips are real physics in MuJoCo: the humanoid moves only with its motors, imitating the mocap.

## Stage 1 — Move like a human, naturally

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| Stand still, relaxed | — | ⬜ | no clips yet | |
| **Balance on one foot** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/un_pie__49_18.gif?raw=true)<br>ok | 🟡 | 100% · 10.7 cm |  |
| Crouch and stand back up | — | ⬜ | no clips yet | |
| Walk forward | — | ⬜ | no clips yet | |
| **Walk backward** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/hacia_atras__69_34.gif?raw=true)<br>ok | ✅ | 100% · 6.8 cm |  |
| **Side steps** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/lateral_defensivo__78_25.gif?raw=true)<br>ok | ✅ | 100% · 10.0 cm |  |
| Turn in place | — | ⬜ | no clips yet | |
| Walk while changing direction | — | ⬜ | no clips yet | |
| Jog | — | ⬜ | no clips yet | |
| **Run** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/correr_recto__127_09.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/correr_recto__104_37.gif?raw=true)<br>fails 0% | 🟡 | 33% · 11.1 cm | 104_37 (0/5), 104_48 (0/5) |
| **Start from standstill** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/arrancar__127_04.gif?raw=true)<br>ok | ✅ | 100% · 6.0 cm |  |
| **Brake to a stop** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/frenar_en_seco__127_05.gif?raw=true)<br>ok | ✅ | 100% · 7.6 cm |  |
| **Two-footed jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/dos_pies__131_07.gif?raw=true)<br>ok<br>![fails 20%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/dos_pies__124_11.gif?raw=true)<br>fails 20% | 🟡 | 73% · 10.3 cm | 124_11 (1/5) |
| **Get up from the ground** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/levantarse__140_01.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/levantarse__140_03.gif?raw=true)<br>fails 0% | 🟡 | 75% · 9.5 cm | 140_03 (0/5) |
| Fall safely and recover | — | ⬜ | no clips yet | |

## Stage 2 — Athletic movement for football (no ball)

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| Sprint | — | ⬜ | no clips yet | |
| **Jog into a run** | ![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/trote_a_carrera__104_01.gif?raw=true)<br>fails 0% | ❌ | 0% · — | 104_01 (0/5) |
| **Run, stop and run again** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/correr_parar_correr__127_19.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/correr_parar_correr__127_17.gif?raw=true)<br>fails 0% | 🟡 | 50% · 8.8 cm | 127_17 (0/5) |
| **90° cut while jogging** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/corte_90_trote__16_44.gif?raw=true)<br>ok | ✅ | 100% · 9.4 cm |  |
| **90° cut while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/corte_90_carrera__16_51.gif?raw=true)<br>ok | 🟡 | 100% · 10.8 cm |  |
| **Turn while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/giro_corriendo__127_16.gif?raw=true)<br>ok | ✅ | 100% · 8.2 cm |  |
| **Fast lateral shuffle** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/lateral_corriendo__127_13.gif?raw=true)<br>ok | ✅ | 100% · 9.8 cm |  |
| **Running jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/con_carrera__127_21.gif?raw=true)<br>ok | 🟡 | 100% · 10.5 cm |  |
| **One-footed hops** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/saltos_un_pie__132_23.gif?raw=true)<br>ok | ✅ | 100% · 8.0 cm |  |
| Jump to head the ball | — | ⬜ | no clips yet | |
| **Football kick motion (no ball)** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-22-base/patear_balon_futbol__10_01.gif?raw=true)<br>ok | ✅ | 100% · 7.3 cm |  |

## Your review

Copy this block into your review (**Review changes** button), give each skill a score and comment on what looks wrong.
- **5:** indistinguishable from a person · **4:** natural with minor details · **3:** visibly artificial
  · **2:** robotic or odd · **1:** unnatural. Leave empty whatever you don't want to grade.
- When you submit the review, within ~1 min a bot commit stores your scores in the PR and recomputes the checklist.
- Then: **merge** = this model becomes the official one. **Close without merging** = it is discarded.

```yaml
naturalness:
  un_pie: 
  caminar_atras: 
  caminar_lateral: 
  correr: 
  arrancar: 
  frenar: 
  saltar_dos_pies: 
  levantarse: 
  trote_a_carrera: 
  correr_parar_correr: 
  corte_90_trote: 
  corte_90_carrera: 
  giro_corriendo: 
  lateral_corriendo: 
  salto_con_carrera: 
  saltos_un_pie: 
  gesto_patada: 
comments: |
  
```
