# Run 2026-12-14-0622: Phase 3b: tracker fine-tuning on CMU clips

> ⛔ **Automatically rejected:** lost 1 (con_carrera) and gained 0. No review needed.

- **Cost of the run:** ≈ $0.81 (g6.xlarge spot, 55 min; measurement and clips off the GPU, $0)
- **Does it (100% success, error < 10 cm):** 18 skills measured in MuJoCo, 5 tries per clip.
- **Compilation of all clips:** [compilacion.mp4](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/compilation.mp4?raw=true).
- **What changed:** Starts from: approved model (2026-12-11-0802). Trained 45 min (cumulative steps: 7864320).
- **Gained "does it":** none
- **⚠️ Lost "does it":** con_carrera
- **Internal evaluation during training (success):** 0.924 → 0.914 → 0.926 → 0.916. The best checkpoint is used (0.926). Stop: time: 45 min of training.

The clips are real physics in MuJoCo: the humanoid moves only with its motors, imitating the mocap. **Left: approved model · right: new model.**

## Stage 1 — Move like a human, naturally

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| **Stand still, relaxed** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/de_pie__140_06.gif?raw=true)<br>ok | ✅ | 100% · 6.3 cm |  |
| **Balance on one foot** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/un_pie__49_18.gif?raw=true)<br>ok | ✅ | 100% · 8.2 cm |  |
| **Crouch and stand back up** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/agacharse__69_75.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/agacharse__23_14.gif?raw=true)<br>fails 0% | 🟡 | 75% · 7.1 cm | 23_14 (0/5) |
| **Walk forward** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/caminar__35_01.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/caminar__16_15.gif?raw=true)<br>fails 0% | 🟡 | 75% · 6.7 cm | 16_15 (0/5) |
| **Walk backward** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/hacia_atras__69_34.gif?raw=true)<br>ok | ✅ | 100% · 6.3 cm |  |
| **Side steps** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/lateral_defensivo__78_25.gif?raw=true)<br>ok | ✅ | 100% · 8.9 cm |  |
| **Turn in place** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/girar_en_sitio__69_16.gif?raw=true)<br>ok | ✅ | 100% · 6.9 cm |  |
| **Walk while changing direction** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/caminar_girando__69_20.gif?raw=true)<br>ok | ✅ | 100% · 5.7 cm |  |
| **Jog** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/trotar__35_18.gif?raw=true)<br>ok | 🟡 | 100% · 11.7 cm |  |
| **Run** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/correr_recto__127_09.gif?raw=true)<br>ok | 🟡 | 100% · 10.3 cm |  |
| **Start from standstill** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/arrancar__127_04.gif?raw=true)<br>ok | ✅ | 100% · 6.4 cm |  |
| **Brake to a stop** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/frenar_en_seco__127_05.gif?raw=true)<br>ok | ✅ | 100% · 7.3 cm |  |
| **Two-footed jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/dos_pies__124_11.gif?raw=true)<br>ok | ✅ | 100% · 9.4 cm |  |
| **Get up from the ground** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/levantarse__140_03.gif?raw=true)<br>ok | ✅ | 100% · 9.7 cm |  |
| **Fall safely and recover** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/caer_seguro__128_10.gif?raw=true)<br>ok<br>![fails 0%](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/caer_seguro__127_23.gif?raw=true)<br>fails 0% | 🟡 | 50% · 15.9 cm | 127_23 (0/5), 90_16 (0/5) |

## Stage 2 — Athletic movement for football (no ball)

| Skill | Clip | Does it | Success · error | Failures |
|---|---|---|---|---|
| Sprint | — | ⬜ | no clips yet | |
| **Jog into a run** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/trote_a_carrera__127_04.gif?raw=true)<br>ok | ✅ | 100% · 5.7 cm |  |
| **Run, stop and run again** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/correr_parar_correr__127_19.gif?raw=true)<br>ok | ✅ | 100% · 6.9 cm |  |
| **90° cut while jogging** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/corte_90_trote__16_44.gif?raw=true)<br>ok | ✅ | 100% · 8.7 cm |  |
| **90° cut while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/corte_90_carrera__16_51.gif?raw=true)<br>ok | 🟡 | 100% · 10.6 cm |  |
| **Turn while running** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/giro_corriendo__127_16.gif?raw=true)<br>ok | ✅ | 100% · 8.9 cm |  |
| **Fast lateral shuffle** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/lateral_corriendo__127_13.gif?raw=true)<br>ok | ✅ | 100% · 8.2 cm |  |
| **Running jump** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/con_carrera__127_21.gif?raw=true)<br>ok | 🟡 | 100% · 10.3 cm |  |
| **One-footed hops** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/saltos_un_pie__132_23.gif?raw=true)<br>ok | ✅ | 100% · 7.6 cm |  |
| **Jump to head the ball** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/cabecear__13_12.gif?raw=true)<br>ok | ✅ | 100% · 8.8 cm |  |
| **Football kick motion (no ball)** | ![ok](https://github.com/brando93/training-humanoid-football/blob/media/runs/2026-12-14-0622/patear_balon_futbol__10_01.gif?raw=true)<br>ok | ✅ | 100% · 6.4 cm |  |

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
  de_pie: {score: , vs_previous: , defects: []}
  un_pie: {score: , vs_previous: , defects: []}
  agacharse: {score: , vs_previous: , defects: []}
  caminar: {score: , vs_previous: , defects: []}
  caminar_atras: {score: , vs_previous: , defects: []}
  caminar_lateral: {score: , vs_previous: , defects: []}
  girar_en_sitio: {score: , vs_previous: , defects: []}
  caminar_girando: {score: , vs_previous: , defects: []}
  trotar: {score: , vs_previous: , defects: []}
  correr: {score: , vs_previous: , defects: []}
  arrancar: {score: , vs_previous: , defects: []}
  frenar: {score: , vs_previous: , defects: []}
  saltar_dos_pies: {score: , vs_previous: , defects: []}
  levantarse: {score: , vs_previous: , defects: []}
  caer_seguro: {score: , vs_previous: , defects: []}
  trote_a_carrera: {score: , vs_previous: , defects: []}
  correr_parar_correr: {score: , vs_previous: , defects: []}
  corte_90_trote: {score: , vs_previous: , defects: []}
  corte_90_carrera: {score: , vs_previous: , defects: []}
  giro_corriendo: {score: , vs_previous: , defects: []}
  lateral_corriendo: {score: , vs_previous: , defects: []}
  salto_con_carrera: {score: , vs_previous: , defects: []}
  saltos_un_pie: {score: , vs_previous: , defects: []}
  cabecear_salto: {score: , vs_previous: , defects: []}
  gesto_patada: {score: , vs_previous: , defects: []}
comments: |
  
```
