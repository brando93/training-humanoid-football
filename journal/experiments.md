# Experiment journal

Format of each entry:

```
## YYYY-MM-DD — <short title>
- Hypothesis: change X to move metric Y
- Change: PR #N, config/commit
- Result: metrics before → after, realism note
- Decision: keep / revert / iterate
```

## 2026-11-22 — Kickoff
- Infrastructure I1 ready on AWS; repo created. No training yet.

## 2026-11-22 — Infrastructure I2–I4
- I2: OIDC working (after adjusting to the immutable subject format). I3: VPC without NAT, S3, IAM; fixed cost $0.
- Base change: the MaskedMimic SMPL checkpoint no longer exists → Anatomical SOMA + GPC prior.
- End goal redefined: Unreal 5 mini-game with embedded MuJoCo (plan v3).
- Cost correction: g6.2xlarge spot ~$0.75/h (not ~$0.45) → ~1.3 h/day; g4dn.2xlarge ~$0.26/h as an alternative to evaluate.
- AMI build: 3 failed attempts (Packer variables, Isaac Lab installation, numpy clash), each one
  terminated by itself and costing cents. Month's spend after the day: $0.28.

## 2026-11-22 — MuJoCo gate on the Mac (first real result)
- Hypothesis: the pretrained Anatomical SOMA tracker (trained in Isaac Lab) holds up in MuJoCo, the game's physics.
- Change: single local environment (Python 3.12) + `make soma-mujoco-eval`, on CPU without a GPU.
- Result: 10/10 BONES-SEED (mini) clips without falls; mean position error 4.5 cm (max 14 cm);
  rotation 0.19 rad (~11°) on average, 0.75 rad max; mean joint error 0.11 rad; 7.7% of frames with high jerk.
- Decision: the Isaac Lab → MuJoCo → Unreal route is viable. Jerk and rotation spikes are what to watch
  for realism. Next: see it on video and start Phase 0.
- Phase 0 measured: PPO ~4,900 steps/s on the M3 Pro; "stand" (300k) ~1 min.

## 2026-11-22 — First video of SOMA in MuJoCo (Mac)
- Recorded from the MuJoCo viewer (`mjpython`, key L) with two projectiles (key J): 17.5 s at 30 fps.
- Visual: closely follows the reference markers; includes a get-up-from-the-ground clip; after the projectiles
  it stays upright (`OK` on every step). Frames in `docs/media/2026-11-22-soma-mujoco-frames.jpg`.
- ProtoMotions also stores the simulated motion (`.motion`): a basis for exporting animation to Unreal.
- Pending: Brandon's realism score (1–5).

## 2026-11-22 — Phase 3a: basic-skills battery with CMU clips
- Hypothesis: the pretrained tracker can perform a football player's basic skills on data it never saw.
- Change: our own CMU (ASF/AMC) → Anatomical SOMA retargeting (`retarget/`), 55 clips, IK error ~3 cm; battery in
  MuJoCo in parallel (`retarget/run_battery_3a.py`).
- Result: all 18 skills succeeded at least once; football kick 6/6. Reliability < 90% on
  fast running, jog→run, one foot and getting up face-down. Evaluation is stochastic (results change
  between tries). Clips from subject 143 (child) and clips < 1 s dropped as unfair tests.
- Decision: move to 3b/3c (GPU fine-tuning on these clips + commands) once AWS approves the quota.
  Local to-dos: 5 repetitions per clip for reliable statistics, and retargeting smoothing.

## 2026-11-22 — Reliability ×5, smoothing dropped, GPU on AWS and cost guard
- ×5 evaluation per clip (`retarget/eval_repeat.py`): 47/54 clips at 100%. Consistent failures on 4 short running clips
  that start mid-run (104_01 also had 0.46 s without data: `clean_trial` trims it, still fails).
  Truly unstable: 124_11, 144_05, 140_03.
- Retargeting smoothing: does not lower simulation jerk (14.9% → 16.1%) and worsens "one foot"; dropped.
  The jerk comes from the tracker → tackled with fine-tuning (3b).
- Video: `retarget/record_clip.py` records the tracker in MuJoCo; compilation of 11 clips (39 s) for Brandon.
- AWS: G quota approved (8 vCPU spot and on-demand); Isaac Sim EULA accepted by Brandon (SSM).
  g4dn.2xlarge without spot capacity in us-east-1a–d; g6.2xlarge (L4) available in us-east-1d at $0.73/h.
- L4 test (`scripts/remote/gpu-bench.sh`, 2048 environments, 30 iterations, 55 CMU clips): startup ~13 min
  (Isaac Sim + torch compilation), then ~12 s per epoch of 65,536 steps → ~5,500 steps/s (~20M/h).
  Test cost ≈ $0.40.
- Cost guard deployed and tested: with a 1-min limit it terminated the real instance; limit restored to 100 min.
- Next: Phase 3b (tracker fine-tuning on the 55 clips from the pretrained checkpoint), measured with the
  MuJoCo battery before/after. Improve startup (shader/compilation cache in the AMI).

## 2026-11-23 — Failed 3b run, safe training and short GPU test
- Run `2026-11-23-0546` (~$1.10): 47/53 → 0/53 clips. Verified causes: the actor learning rate of the from-scratch
  recipe (5e-4 Muon, KL 0.99 on the first step), normalization drifting toward our 53 clips, evaluation every
  200 epochs and use of the last checkpoint. (The first diagnosis, "missing critic", was wrong: it is included.)
- Change: `training/train_safe.py` + `training/fase3b_finetune.py` (frozen normalization, critic warm-up,
  rate 5e-5, stop, best checkpoint), `make preflight` ($0) and a short GPU test.
- Short L4 test (~$0.30, 8 min): critic error 1,493 → 624, explained variance 0.90 → 0.96, reward
  2.5 → 3.46 with the actor frozen (in the failed run it dropped to 0.7). Internal evaluation 0.906 → 0.887 with the actor
  frozen = ±0.02 noise (the 0.05 stop margin covers it). It never reached unfreezing the actor (epoch 9):
  the clock counted compilation and each 53-clip evaluation takes minutes → clock from epoch 1,
  evaluation every 20 epochs.
- Decision: the full run is now protected (stop + best checkpoint + exit without improvement, worst case ≈ $0.55
  without damage); re-enable the daily loop after the merge.

## 2026-11-24 — Run 2026-11-24-0250 and the cost/quality plan
- **Result:** 47 → 49/53 clips at 100% (gained 124_11 two feet and 140_03 get up), no losses, jerk 14.9 → 13.6%.
  Internal evaluation 0.906 → 0.925 (epoch 60). Approved by merge (PR 8); Brandon's review: checklist 12/37.
- **Pipeline failure:** measurement and clips (CPU) didn't finish before the 90-min forced shutdown. Rescued on the
  Mac in 11 min with `scripts/rescue-run.sh` (now `scripts/measure-run.sh`).
- **Where the GPU time went (87 min, $1.29):** startup 13 · pure training 19 · internal evaluations 17
  (5 × ~200 s) · measurement/clips on GPU 36+. Only 22% was learning.
- **`unstable_end` was a video artifact:** running clips last 1.5–3.7 s and were recorded for 8 s; when the
  clip ends ProtoMotions resets the episode. The video now lasts one pass of the clip.
- **Changes:** the GPU only trains (TRAINED) and GitHub Actions measures and records ($0, `measure-run.yml`); internal
  evaluation every 40 epochs; training on `data/cmu_soma_train.pt` (49 clips, without 104_01/104_37/104_48/127_17, which fail due to data).
  Estimate: ~$0.65 per run (~50 min of GPU) instead of $1.29.

## 2026-11-24 (afternoon) — Batch 2: more clips to practice

- **Clips:** from 53 measured + 0 extra to **88 measured + 120 training-only** (CMU, free use). GPU set `cmu_soma_train_v2.pt`: 208 clips (previously 49).
- **Replacements:** the 4 broken clips (104_01, 104_37, 104_48, 127_17) were swapped for healthy clips of the same skills.
- **Sprint:** no clips. CMU runs last ~1.2 s and stay under ~4.5 m/s; a real sprint exceeds 7 m/s.
- **Untrained measurement** (approved model 2026-11-24-0250, ×5, 43 new clips, 10 min on the Mac):

| Skill | Result |
|---|---|
| Stand, turn in place, walk while turning, jump to reach, jog into a run, run-stop-run | Already done: 100%, error < 10 cm |
| Jog | 100%, but 12.5 cm error |
| Crouch | 75% (fails 23_14) |
| Walk | 75% (fails 16_15, 34 cm error: check the retarget) |
| Run straight | 75% (fails 127_08) |
| Fall safely | 50%, 18 cm error |

- **Determinism:** with the fine-tuned model, the 5 repetitions always give the same result (0 mixed clips out of 96; error varies ≤ 4 cm). The base tracker had 2 mixed clips out of 54.
- **Capacity problem:** measuring 88 clips ×5 costs ~440 evaluations (~29 s of CPU each). On a 2-core runner that is ~1.5–2 h per run, more than a private repo's 2,000 free min/month. The crons dropped from 24 to 5 wake-ups a day.
- **Decision (Brandon):** the repo becomes public. Actions has no minute limit for public repos and uses 4-core runners, so the estimated measurement is ~1 h per run, free and without touching AWS. Making it public enabled secret scanning, push protection and mandatory approval of fork workflows.

## 2026-11-25 — Run 2026-11-25-1812: no improvement, and why it couldn't be seen
- **Last night (2026-11-25-0037):** failed after 9 min ($0.27). Resuming inside `results/fase3b` made ProtoMotions use the frozen config and look for an old clip set. Fixed in PR 13 (warm start from the approved model); short GPU test OK ($0.33).
- **Full run with set v2 (208 clips, ~$0.85):** internal score 0.942 → 0.938 (196 → 195 of 208). The guard rejected it: no candidate and no PR.
- **Why improvement wasn't visible:** the internal score was only the success rate, and a clip only fails once the body drifts > 50 cm. It doesn't measure tracking quality (the checklist asks for < 10 cm), and a whole clip has to go from failing to succeeding to count.
- **Change:** score = success − mean position error (m). Lowering the mean error by 5 mm is worth one clip. The detail of each evaluation is stored (success, error in cm, indices of failing clips). Improvement threshold: 0.002. The real gate is still measure-run in MuJoCo, with rejection on regression.
- **Timeout:** the hard backstop was TRAIN_MIN + 15 and cut the epoch-120 evaluation (Isaac startup, ~13 min, falls inside the process). It is now + 25; train_safe's time stop does not change.

## 2026-12-06 — Rotating recipe: stop repeating what fails
- **Diagnosis:** from 2026-11-27 to 2026-12-05 six daily runs gave exactly the same result (0.8571 → 0.8295) and all were rejected. The model gets worse once the actor is unfrozen.
- **Change:** `configs/recipes.yaml` with 4 recipes (actor learning rate 5e-5, 1e-5 and 2e-6; critic warm-up 20 or 40 epochs; 35 or 45 min). With the same starting model and the same clip set, each rejected run moves on to the next recipe (marker `reports/runs/<id>/RECIPE`). It goes back to the first when a model is approved or the set changes.
- **Hypothesis:** some recipe with smaller steps improves the internal score without losing clips. Metric: starting vs best internal score, and runs with a PR per week.
- **Test:** `make preflight` on CPU with the most different recipe (rate 2e-6): OK, KL 2e-10.

## 2026-12-06 — Baseline measurement: make the checklist show what it can already do
- **Problem:** the official checklist dates from 2026-11-23. Batch 2 (8 new skills, 2026-11-24) was only measured by hand on the Mac; since no run improved, it was never measured in Actions or added to the checklist.
- **Change:** if there is no run to measure and `configs/skills_cmu.yaml` or the approved model changed since the last baseline measurement, `measure-run.yml` measures the approved model without training (`<date>-base`, $0) and opens its PR with an up-to-date checklist. Those PRs don't block the daily run or change the approved model.
- **Metric:** skills with "does it" in the checklist (12 of 37 today; the hand measurement of 11-24 suggests ~6 more).

## 2026-12-06 — Daily watchdog and second attempt
- **Change:** `watchdog.yml` (23:47 UTC) checks failed workflows, whether there was a run and its outcome, consecutive rejections (warns once every recipe has been tried), monthly spend, a run PR without review for > 3 days, and the stage gate. It writes a daily comment on the "Daily training status" issue; if something breaks, it mentions Brandon and the workflow goes red.
- **Second attempt:** `daily-train` also runs at 20:07 UTC and only launches if the 16:07 attempt failed (e.g. no spot capacity, as on 2026-12-04).

## 2026-12-07 — Repository in English
- **Change:** code, comments, logs, docs, configs, prompts and workflows translated to English; the repo is public and
  should read well to anyone. Stable ids that key history, S3 media and measurements (skill ids such as `caminar`,
  clip groups in `configs/skills_cmu.yaml`) are kept. The review block now uses `naturalness` / `score` /
  `vs_previous` / `defects` / `comments`; the parser still accepts the Spanish keys. The watchdog renames the
  existing issue to "Daily training status" on its next run.
- **No effect on training:** recipes keep the same values (only their names changed); the run marker key is unchanged.

## 2026-12-10 — Measurement upload failed on expired AWS credentials
- measure-run failed on 12-09 and 12-10 at the last step (`ExpiredToken` on S3). Measuring 88 clips ×5 plus the
  comparison clips now takes ~2 h 15 min, and the OIDC session of `humanoid-gha-runs` lasts 1 h. Nothing was uploaded,
  so runs 2026-12-08-0459 and 2026-12-10-0615 have no DONE and no PR.
- Fix without touching IAM: `measure-run.sh` stops before uploading (`SKIP_UPLOAD=1`), the workflow takes fresh
  credentials and uploads in a separate step (`UPLOAD_ONLY=1`). Job timeout 150 → 240 min (it was close to the limit).
- The watchdog no longer turns its own workflow red on alerts: the 🚨 comment is the notification; the red run only
  duplicated the failure email.

## 2026-12-12 — Claude reviews naturalness
- Brandon cannot review every run. Claude reviews instead: `scripts/review/contact_sheets.sh` turns each run GIF into
  a 12-frame sheet (approved | new); a scheduled task in the Claude desktop app scores each skill against real
  football movement and posts the `naturalness:` block (`docs/claude_review.md`), with a MERGE / CLOSE verdict.
- First test on run 2026-12-10-0615: the kick matches the approved model; on `levantarse` 140_03 the new model falls
  back while getting up and the approved one stands. That confirms the automatic rejection was right there.

## 2026-12-12 — Rejection rule and longer runs
- Automatic rejection now only when a run loses more "does it" skills than it gains, or loses a basic one
  (`de_pie`, `caminar`, `levantarse`). The old rule (any loss) discarded 2026-12-10-0615 (+7, -1).
  Runs that pass go to Claude's visual review; only those Claude approves reach Brandon's phone.
- Every recipe trains 45 min (was 35), the most the 90-min forced shutdown allows. The `lr_5x_lower_more_time`
  recipe only differed by its 45 min, so it is gone (three recipes rotate).
- Curriculum goal set by Brandon: a new clip batch unlocks when the current one reaches 97% (does it + natural).

## 2026-12-15 — Measure every hour instead of three fixed slots
- **Problem:** GitHub delays scheduled workflows by hours. Run 2026-12-14-0622 finished training at ~07:40 UTC;
  the delayed measure-run slots had already fired at 07:02, so it waited until the next day (PR 35 opened 30 h after
  training).
- **Change:** `measure-run.yml` polls every hour (`17 * * * *`). With nothing to measure it only lists S3 and ends in
  seconds; the existing concurrency group keeps one measurement at a time. Cost: $0 (public repo, S3 listing).
- **Metric:** hours from TRAINED to the run PR (target < 4 h; it was 30 h for 2026-12-14-0622).

## 2026-12-15 — Measurement noise no longer rejects runs
- **Problem:** 2026-12-14-0622 was rejected for "losing" `con_carrera`: still 100% success, error 10.3 cm vs the
  10 cm limit (9.9 cm before). Five tries per clip leave a few millimetres of noise, and that decided the run.
- **Change 1:** `retarget/remeasure_borderline.py` gives 5 more tries (10 in total) to skills whose "does it" flipped
  or whose error is within 1 cm of the limit, and merges them into the run's evaluation. On 2026-12-14-0622 that is
  5 skills; measuring everything ×10 would exceed the 240-min job.
- **Change 2:** for the automatic rejection a skill only counts as lost if it fails some try or its error goes past
  10 + 1 cm. Skills just over the limit are listed in the report ("not counted as lost") and the checklist still
  shows them without "does it" until they are back under 10 cm.
- **Metric:** fewer runs rejected for losses within the margin; measurement time +10-20 min, $0.

## 2026-12-15 — Anchor to the approved model (stop forgetting)
- **Problem:** runs lose skills they already had while improving others (2026-12-14-0622 lost `con_carrera`;
  2026-12-10-0615 lost `levantarse`). All skills share the same weights, and PPO drifts on clips it is not focused on.
- **Change:** `training/train_safe.py` keeps a frozen copy of the starting actor and adds
  `ANCHOR_COEF * KL(approved || current)` to the actor loss on every minibatch (logged as `actor/anchor_kl`).
  Off unless the recipe sets it. New recipe `base_anchor` (base rates + `ANCHOR_COEF: 1.0`) goes first in the rotation.
- **Checked:** CPU unit check of the KL (0 with equal weights; matches the closed form after a shift; no gradient into
  the anchor). `ANCHOR_COEF=1.0 make preflight` passed ($0, MuJoCo CPU): anchor_kl 0 while the actor is frozen, then
  0.03-0.07 after unfreezing; actor KL 4.7e-10, normalization unchanged.
- **Metric:** fewer lost "does it" skills per run and fewer automatic rejections, at the same cost per run (~$0.81).

## 2026-12-16 — Scaling roadmap to more players
- **Decision (Brandon):** one player first; then duplicate the same player for 1 vs 1; then train real physical
  contact; then 2 vs 2, and grow step by step.
- **Change:** new "Scaling roadmap" section in `docs/plan.md`; phase 9 points to it. Docs only, $0.

## 2026-12-16 — Up to 2 runs per day
- **Data:** December bill $12.93 on day 16, forecast ~$30 (GPU $10.08, EC2-Other $2.47, rest < $0.40). One run
  per day leaves ~$15-20 unused under the $50 cap.
- **Change:** `daily-train.yml` checks every hour and allows up to `MAX_RUNS_PER_DAY: 2` per UTC day. A second run
  launches only when the first one already has its PR and no run PR is open (reviewed). Each run takes the next
  recipe in the rotation. No infra change: the cost guard already caps GPU at $3/day and blocks launches at a $45 bill.
- **Checked:** gate script run locally against today's real state: 1 run launched today, no PR yet -> waits.
- **Metric:** runs per week and checklist progress per week, with the month closing under $45 (expected ~$42).

## 2026-12-16 — Second daily run: match PRs by run id
- **Problem:** the gate counted run PRs by creation date. PR 42 (run 2026-12-15-1237) was opened today, so today's
  run 2026-12-16-0743, still waiting to be measured, looked finished and a second run could start before its review.
- **Change:** `daily-train.yml` counts only PRs whose branch is `run/<today UTC>-*`. Checked against GitHub: today 0
  (waits for 2026-12-16-0743); 2026-12-15 gives 1.

## 2026-12-16 — Recipe rotation: untried recipes first
- **Problem:** run 2026-12-16-0743 repeated `lr_25x_lower_long_critic` (already rejected in 2026-12-15-1237) instead of
  the new `base_anchor`. The rotation used `tried % len`; adding `base_anchor` at the top shifted the count (3 % 4 = 3).
- **Change:** `scripts/remote/train-3b.sh` picks the first recipe not yet tried with the same model and clip set, in
  file order; once all were tried it rotates by count as before. Checked offline against the real markers: the next run
  takes `base_anchor`.
- **Cost of the bug:** one repeated run (~$0.96).

## 2026-12-16 — Chain the loop instead of waiting for crons
- **Problem:** GitHub delays scheduled workflows by hours. Run 2026-12-16-0743 trained at 08:44 UTC and nothing
  measured it for ~7 h (hourly measure-run cron did not fire); the 23:47 watchdog fired at 10:20 the next day.
- **Change:** each step now starts the next one directly (`workflow_dispatch` with the workflow's own token):
  - `daily-train` launch -> new `await-trained` job polls S3 every 2 min (up to 150 min, credentials renewed hourly)
    and starts `measure-run` as soon as `TRAINED` appears; it goes red (email) if nothing is trained.
  - `measure-run` -> `run-pr` (already existed).
  - `run-pr` auto-reject -> `daily-train` (next recipe at once).
  - Merged run PR -> `promote-run` promotes the model, then starts `daily-train`.
  - Run PR closed by Brandon -> new `run-pr-closed` starts `daily-train`.
  The crons stay as a fallback. `daily-train`'s gate (2 per day, wait for review, cost guard) still decides every
  launch; its daily count now includes launches whose workflow later went red.
- **Checked:** YAML parses; `scripts/ci/await-trained.sh` run locally against real S3 with a fake `gh`: finds
  2026-12-16-0743 and would start measure-run.
- **Metric:** time from TRAINED to PR under ~2.5 h (measurement time), and from review to next launch under ~5 min.

## 2026-12-16 — run-pr-closed: use `pull_request`
- **Problem:** the new `run-pr-closed` workflow failed to start (startup_failure on PR 46): GitHub blocks
  `pull_request_target` on public repositories by default.
- **Change:** trigger on `pull_request` closed instead. Run PRs come from branches of this repo, so the token can
  dispatch `daily-train`; fork PRs get a read-only token. The workflow checks out nothing. No Actions policy changed.

## 2026-12-17 — Roadmap step by step and daily automation in the plan
- **Why (Brandon):** make the path to the goal and the daily automation explicit before starting the interactive demo.
- **Change:** `docs/plan.md` gets "Roadmap: step by step" (milestones M1–M7 with what Brandon sees, done criterion,
  estimate and status), "Daily automation" (the chained loop, who does what, safety) and an updated schedule.
  Phase 3b now includes the interactive demo (M2).
- **Checked on real state:** PR 48 merged 06:23 UTC → `daily-train` launched at 06:23 → `await-trained` started
  `measure-run` at 07:21 without waiting for a cron.

## 2026-12-17 — No baseline re-measurement after promoting a run
- **Problem:** after PR 48 was merged, `measure-run` spent ~2 h measuring a "baseline" of the newly approved model
  (2026-12-17-base). That model had just been measured in its own run with the same clips, and the measurement
  concurrency group made the next run (launched 06:23 UTC) wait behind it.
- **Change:** `measure-run.yml` skips the baseline when the approved model comes from a run that has `DONE` and the
  clip list has not changed since that run. A clip-list change still triggers a baseline, as before.
- **Checked:** the date comparison on the real values (clips changed 2026-12-12, approved run 2026-12-16-0743 →
  skip; a clip change on 2026-12-17 → baseline due).
- **Metric:** time from TRAINED to run PR stays at the measurement time (~2–2.5 h) after a merge.

## 2026-12-17 — Interactive demo on the Mac (roadmap M2, first version)
- **What:** `make demo` opens the MuJoCo viewer with the approved model (`make demo-model` downloads it,
  ~110 MB, ~$0.01). Number keys queue a skill (walk, jog, run, brake, 90° cut, turn while running, two-footed jump,
  header jump, kick motion, walk backward); the humanoid starts it from where it is and goes back to standing when
  it ends. Real physics: the tracker only sends motor targets.
- **How (`retarget/demo_play.py`, no change to ProtoMotions):** one motion library with one clip per key; on each
  key the clip is turned to the humanoid's heading and started at the frame whose joint angles and speed best match
  the humanoid now (motion matching); XY follows the humanoid (`realign_motion_with_humanoid_on_each_step`); a
  finished clip never ends the episode; after 1 s on the ground the demo presses R (restart standing).
- **Measured (headless script of 12 keys, `DEMO_KEYS=... DEMO_RECORD=...`):**
  - Starting every clip at its first frame: 2 falls in 10 keys, all run/jog -> stand.
  - Through "Brake to a stop" without matching: 5 falls; with matching: 5 falls (the brake clip fails as a bridge).
  - Motion matching: 3 falls in 12 keys. Through "Walk" after running: 3 falls (kept: walking down looks better).
  - Every fall is at the end of a run or jog: the model was trained on clips from their own start, never on
    transitions between skills. That is milestone M3's job (transitions in training).
- **Checked:** the viewer opens with mjpython on the Mac and lists the keys.

## 2026-12-17 — Pivot: realistic movement in Unreal Engine (plan v5)
- **Why:** Brandon asked why we train a physics body from scratch when Unreal already ships characters that
  run, jump and kick. After the demo and the endurance baseline (0 of 5 tests passed, unnatural motion), the
  answer is that the from-scratch route is research-grade and far from his quality bar.
- **Decision (Brandon):** humanoid only, movement physics only, football-focused, ball later if possible.
  Build on UE 5.8 + Game Animation Sample (motion matching) + football packs, with a physics layer
  (Physics Control / Physical Animation) for weight, inertia, shoves and recovery. Game AI is out of scope.
- **Done:** `daily-train` workflow disabled (no more GPU runs); `docs/plan.md` rewritten as v5 with
  milestones U0–U5; v4 kept below it as reference.
- **Next:** U0, installing UE 5.8 and the Game Animation Sample on the Mac, in a new private repo.

## 2026-12-24 — Unreal workstation on AWS (spot + persistent volume)
- **Why:** Brandon wants Unreal on AWS, not on his Mac, at the lowest cost: a Linux spot instance that dies after
  each session and a persistent volume with Unreal and the project. Next: football packs, then real physics and
  the ball, trained on the same machine.
- **Change:** `infra/terraform/base/ue_workstation.tf` (200 GB data volume, role, launch template),
  `infra/packer/ue/` (Ubuntu 24.04 + NVIDIA + XFCE + Amazon DCV, boot script that attaches `/ue`, idle shutdown),
  `scripts/ue.sh` + `make ue-*`, cost guard honours a per-instance `MaxRunMin` tag (capped at 300 min),
  `docs/ue_workstation.md`.
- **Estimate:** ~$16/month volume + ~$2-3 AMI + ~$0.26/h per session (~$23-25/month at 20 h). Not yet verified
  against live prices: the AWS SSO session was expired while writing this.
- **Not tested yet:** needs Terraform applied by Brandon and a first `make ue-ami`; the first session will check
  the GPU desktop (X + DCV), the volume mount and the idle shutdown.

## 2026-12-24 — Unreal workstation: root disk 80 GB
- **Problem:** the first `make ue-ami` failed in 5 s ($0): the Deep Learning Base image's snapshot is 75 GB, larger
  than the 60 GB root disk in the Packer template and the launch template.
- **Fix:** root disk 80 GB in both; `scripts/ue.sh` passes the 80 GB mapping at launch, so sessions work before the
  launch template change is applied. AMI snapshot estimate updated to ~$4/month.
- **First session (2026-12-24):** AMI `humanoid-ue-20261224-0608` built in 8 min (third attempt; second failed because
  the Packer upload directory did not exist). us-east-1a had no g4dn.2xlarge spot capacity, so `scripts/ue.sh start`
  now tries a list of types; it got g4dn.xlarge ($0.26/h). Checked over SSM: boot service formatted and mounted the
  new volume at `/ue` (186 GB free), DCV console session up, OpenGL renderer = Tesla T4 (direct rendering), Vulkan
  sees the T4, forced shutdown scheduled at 4 h. Not yet checked: the browser connection and the idle shutdown.
- **Root disk filled (2026-12-24):** Firefox downloaded the Unreal zip (UE 5.9.0, 27+ GB) to `~/Downloads` on the
  80 GB root disk and the desktop froze. Fixed live (partial file deleted, Firefox closed, `~/Downloads` -> `/ue/downloads`),
  and `boot.sh` now makes that symlink at every boot (takes effect with the next AMI).

## 2026-12-24 — Any computer + daily backups of the Unreal volume
- **Why:** Brandon must be able to open the project from any computer with only GitHub and AWS, and the Unreal
  project lived on a single volume with no backup.
- **Change:** `make setup` (`scripts/setup-client.sh`, macOS/Linux/WSL) installs the client tools, adds the
  `humanoid` SSO profile and signs in; `infra/terraform/base/ue_backups.tf` adds a DLM policy: daily snapshot of
  `humanoid-ue-data`, keep 3 (~$4-6/month). Snapshots also allow recreating the volume in another zone.
- **State:** Unreal 5.9.0 + Fab plugin installed on `/ue/UnrealEngine` (83 GB); first project `HumanoidFootball`
  (Third Person template) being created on a g6.2xlarge spot ($0.79/h, the only GPU with capacity in us-east-1a).
- **Not tested:** `make setup` on a clean machine; the first DLM snapshot runs after Terraform is applied.

## 2026-12-26 — Unreal workstation moves to Windows (Linux workstation removed)
- **Why:** on Linux, Fab could not install the **Game Animation Sample**: it is a "complete project" that only the
  Epic Games Launcher (Windows/Mac) installs, and many marketplace plugins ship Windows/Mac binaries only. My mistake
  was not checking this before choosing Linux; the saving (~$0.18/h of Windows license) does not pay for it.
- **Decision (Brandon):** remove the Linux workstation and build the same thing on Windows. Physics training,
  models, data and evaluations stay on Linux unchanged; editor and training exchange clips/models through S3.
- **Change:** `infra/packer/ue` (Ubuntu) replaced by `infra/ue-windows/` (no Packer: `build-ami.sh` launches an
  on-demand Windows Server 2022 GPU instance tagged `Purpose=ami-build`, provisions it through SSM — NVIDIA GRID
  driver from AWS, Amazon DCV with auth none, AWS CLI, Firefox, auto-logon user, boot/idle scheduled tasks —,
  reboots, checks GPU + DCV, creates `humanoid-ue-win-*` and terminates it). Terraform: the ext4 volume
  `ue_data` (200 GB, Unreal 5.9 Linux + the Third Person test project) is destroyed and `ue_win_data` (150 GB, NTFS
  `U:`) created; IAM gains read access to `ec2-windows-nvidia-drivers`. The Epic launcher installer is only placed on
  the desktop: Brandon installs it and accepts Epic's license.
- **Lost:** ~2 h of the Linux install (Unreal 5.9 can be reinstalled from the launcher); no training artifact.
- **Not tested yet:** the AMI build and the first Windows session (needs Terraform applied first).
- **First Windows session (2026-12-27):** AMI `humanoid-ue-win-20261227-0708` built in 46 min (on-demand g4dn.xlarge,
  ~$0.55): provisioning, auto-logon, GPU and DCV checks all passed. Linux AMI `humanoid-ue-20261224-0608` and its
  snapshot deleted. Session on spot g4dn.xlarge (g4dn.2xlarge had no capacity). **Bug:** `boot.ps1` named its
  metadata helper `Md`, but in PowerShell the alias `md` (= mkdir) wins over a function, so the boot task created
  folders instead of reading metadata and stopped before attaching `U:` (and before scheduling the forced shutdown;
  the cost guard's MaxRunMin check still covered the instance). Renamed to `Get-Meta`; patched live on the session;
  the next `make ue-ami` bakes the fix.
