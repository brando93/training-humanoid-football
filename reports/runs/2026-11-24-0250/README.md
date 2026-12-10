# Run 2026-11-24-0250: Phase 3b: tracker fine-tuning on CMU clips

- **Cost of the run:** ≈ $1.29 (g6.2xlarge spot, 87 min; measurement and clips rescued on the Mac)
- **Does it (100% success, error < 10 cm):** 12 skills measured in MuJoCo, 5 tries per clip.
- **Compilation of all clips:** [compilacion.mp4](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/compilacion.mp4?raw=true).
- **What changed:** Starts from: NVIDIA tracker (compared with 2026-11-22-base). Trained 35 min; best checkpoint at epoch 60.
- **Gained "does it":** dos_pies, levantarse, un_pie
- **⚠️ Lost "does it":** none
- **Internal evaluation during training (success):** 0.906 → 0.906 → 0.906 → 0.924 → 0.924. The best checkpoint is used (0.925). Stop: None.

The clips are real physics in MuJoCo: the humanoid moves only with its motors, imitating the mocap. **Left: approved model · right: new model.**

## Stage 1 — Move like a human, naturally

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| Stand still, relaxed | — | ⬜ | no clips yet | |
| **Balance on one foot** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/un_pie__49_18.gif?raw=true)<br>ok | ✅ | 100% · 7.9 cm |  |
| Crouch and stand back up | — | ⬜ | no clips yet | |
| Walk forward | — | ⬜ | no clips yet | |
| **Walk backward** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/hacia_atras__69_34.gif?raw=true)<br>ok | ✅ | 100% · 6.6 cm |  |
| **Side steps** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/lateral_defensivo__78_25.gif?raw=true)<br>ok | ✅ | 100% · 8.7 cm |  |
| Turn in place | — | ⬜ | no clips yet | |
| Walk while changing direction | — | ⬜ | no clips yet | |
| Jog | — | ⬜ | no clips yet | |
| **Run** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/correr_recto__127_09.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/correr_recto__104_37.gif?raw=true)<br>fails 0% | 🟡 | 33% · 10.8 cm | 104_37 (0/5), 104_48 (0/5) |
| **Start from standstill** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/arrancar__127_04.gif?raw=true)<br>ok | ✅ | 100% · 6.0 cm |  |
| **Brake to a stop** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/frenar_en_seco__127_05.gif?raw=true)<br>ok | ✅ | 100% · 7.6 cm |  |
| **Two-footed jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/dos_pies__124_11.gif?raw=true)<br>ok | ✅ | 100% · 9.7 cm |  |
| **Get up from the ground** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/levantarse__140_03.gif?raw=true)<br>ok | ✅ | 100% · 9.8 cm |  |
| Fall safely and recover | — | ⬜ | no clips yet | |

## Stage 2 — Athletic movement for football (no ball)

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| Sprint | — | ⬜ | no clips yet | |
| **Jog into a run** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/trote_a_carrera__127_04.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/trote_a_carrera__104_01.gif?raw=true)<br>fails 0% | 🟡 | 50% · 4.7 cm | 104_01 (0/5) |
| **Run, stop and run again** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/correr_parar_correr__127_19.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/correr_parar_correr__127_17.gif?raw=true)<br>fails 0% | 🟡 | 50% · 8.5 cm | 127_17 (0/5) |
| **90° cut while jogging** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/corte_90_trote__16_44.gif?raw=true)<br>ok | ✅ | 100% · 9.1 cm |  |
| **90° cut while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/corte_90_carrera__16_51.gif?raw=true)<br>ok | 🟡 | 100% · 10.4 cm |  |
| **Turn while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/giro_corriendo__127_16.gif?raw=true)<br>ok | ✅ | 100% · 8.2 cm |  |
| **Fast lateral shuffle** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/lateral_corriendo__127_13.gif?raw=true)<br>ok | ✅ | 100% · 8.0 cm |  |
| **Running jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/con_carrera__127_21.gif?raw=true)<br>ok | 🟡 | 100% · 10.0 cm |  |
| **One-footed hops** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/saltos_un_pie__132_23.gif?raw=true)<br>ok | ✅ | 100% · 7.8 cm |  |
| Jump to head the ball | — | ⬜ | no clips yet | |
| **Football kick motion (no ball)** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-11-24-0250/patear_balon_futbol__10_01.gif?raw=true)<br>ok | ✅ | 100% · 6.7 cm |  |

## Your review

Copy this block into your review (**Review changes** button). Per skill: `score` 1–5, `vs_previous`
(better / same / worse than the left) and `defects`. Leave empty whatever you don't want to grade.
- **Score:** 5 indistinguishable from a person · 4 natural with minor details · 3 visibly artificial ·
  2 robotic or odd · 1 unnatural (≥ 4 = natural).
- **Defects:** `sliding`, `stiff`, `jerky`, `falls`, `unstable_end`, `odd_posture`, `odd_arms`,
  `fails`, `other`. Each triggers a concrete adjustment: see the [review guide](../../../docs/review_guide.md).
- When you submit the review, within ~1 min a bot commit stores your scores in the PR and recomputes the checklist.
- Then: **merge** = this model becomes the official one. **Close without merging** = it is discarded.

```yaml
naturalness:
  un_pie: {score: , vs_previous: , defects: []}
  caminar_atras: {score: , vs_previous: , defects: []}
  caminar_lateral: {score: , vs_previous: , defects: []}
  correr: {score: , vs_previous: , defects: []}
  arrancar: {score: , vs_previous: , defects: []}
  frenar: {score: , vs_previous: , defects: []}
  saltar_dos_pies: {score: , vs_previous: , defects: []}
  levantarse: {score: , vs_previous: , defects: []}
  trote_a_carrera: {score: , vs_previous: , defects: []}
  correr_parar_correr: {score: , vs_previous: , defects: []}
  corte_90_trote: {score: , vs_previous: , defects: []}
  corte_90_carrera: {score: , vs_previous: , defects: []}
  giro_corriendo: {score: , vs_previous: , defects: []}
  lateral_corriendo: {score: , vs_previous: , defects: []}
  salto_con_carrera: {score: , vs_previous: , defects: []}
  saltos_un_pie: {score: , vs_previous: , defects: []}
  gesto_patada: {score: , vs_previous: , defects: []}
comments: |
  
```
