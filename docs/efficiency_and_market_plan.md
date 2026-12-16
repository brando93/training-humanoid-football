# Plan: more efficient training and a scan for pretrained motions

Living document (explorer and planner mode): reviewed every week and before every cost change.
Each item is approved separately.
Last review: 2026-11-27.

## 1. Where a run's money goes today

Run 2026-11-25-1812 on g6.2xlarge spot (L4, ~$0.82/h): ~52 min and ~$0.85 in total.

| Phase | Minutes | % | What it is |
|---|---|---|---|
| Instance startup | ~7 | 13% | boot, download code, clip set (160 MB) and approved checkpoint (320 MB) |
| Isaac Sim / Lab startup | ~13 | 25% | Kit, MJCF→USD conversion, terrain mesh, Warp and torch compilation |
| Internal evaluations | ~10 | 19% | 3 × ~3.3 min, each over the 208 clips |
| **Actual training** | **~22** | **42%** | ~120 epochs × ~11 s |

Only 42% of what we pay for is learning. That is the main lever, before looking for a cheaper GPU.

## 2. Efficiency levers, sorted by estimated savings

| # | Lever | Estimated savings | Cost to try | Risk |
|---|---|---|---|---|
| E1 | **Caches in the AMI**: converted USD, Warp kernels, Kit and torch inductor caches (and the clip set) | 13 → ~3-4 min of startup: −~10 min/run, ~−17% (~$0.14) | Rebuild the AMI (~$0.50 once); the snapshot grows little | Low: if the cache doesn't help, it recompiles as today |
| E2 | **GPU by price/performance**: measure epochs/hour on g4dn.2xlarge (T4, ~$0.25-0.29 spot) and g6.xlarge (L4 with 4 vCPU, ~$0.56-0.72) against g6.2xlarge (~$0.70-0.83) | If the T4 delivers more than ~35% of the L4, it is cheaper per epoch: up to −50-60% | `scripts/remote/gpu-bench.sh`, ~$0.15 per type | Medium: Isaac Sim 6 on T4 is not verified |
| E3 | **Subnet in us-east-1f**: g6.2xlarge spot costs $0.70 there today, vs $0.81-0.83 in the other zones, and it adds one more zone to find capacity (today all of them failed) | ~−15% per hour and fewer days without a run | $0 (Terraform, with your approval) | Low |
| E4 | **Cheaper internal evaluations**: every 60 epochs instead of 40, or only over the 88 measured clips | −3 to −5 min/run (~−8%) | $0 | Low: the real gate is measure-run in MuJoCo |
| E5 | **Make every epoch teach more**: sample failing clips more (ProtoMotions already does this with `motion_weights_rules`; verify it stays active in fine-tuning); review learning rate and warm-up epochs with the new score's data | More progress per dollar, not fewer dollars | $0 of code; measured in the daily runs | Medium |
| E6 | **Longer, less frequent runs**: the fixed startup (~20 min) is paid once per 70 min of training instead of 35 | −~15% per trained minute | $0 | Must respect the daily cap and early stop |

Proposed order: E3 and E4 (free), then E1 and E2 (one short GPU test each, with your yes). E5 and E6 are
decided with the data the new score already stores (PR 14).

**Rule:** no change goes in without measuring cost per run and progress per dollar before and after.
No GPU without a short test, early stop and rejection on regression.

## 3. Market: pretrained motions and models for sports

| Resource | What it offers | License and access | Useful to us? |
|---|---|---|---|
| [Soccer-X](https://github.com/Young2647/Soccer-X-Dataset) ([paper](https://arxiv.org/abs/2411.16216)) | About 10 h of football mocap with a ball (16 OptiTrack cameras, 1.08 M frames), in SMPL format | CC BY-NC-SA 4.0 (non-commercial, share-alike); requested via a form | **Dropped (2026-11-25)**: the agreement only admits staff of educational or research institutions. It would also need the SMPL model (non-commercial) and an SMPL → SOMA retargeter |
| [SoccerBot](https://arxiv.org/abs/2611.06564) (CoRL 2026, [project](https://soccerbot-humanoid.github.io/)) | A proven recipe: tracker on Soccer-X (2.5 h filtered), distilled into a latent prior and a single PPO policy to move, dribble, control and kick (97% kicks in sim) | Paper; **no code, weights or data released** | As a recipe for stage 3: it is almost our "tracker → GPC prior → skills" plan. It confirms the path; it saves no training |
| [GEAR-SONIC](https://huggingface.co/nvidia/GEAR-SONIC) / [GR00T-WholeBodyControl](https://github.com/NVlabs/GR00T-WholeBodyControl) (NVIDIA, 2026) | "Foundation" tracker (100 M frames, 9,000 GPU hours): walk, run, jump, crawl | NVIDIA Open Model License; weights released | **Not directly**: it targets the Unitree G1 robot, not the SOMA body. Useful as a reference for scale |
| [SMPLOlympics](https://www.researchgate.net/publication/381882828_SMPLOlympics_Sports_Environments_for_Physically_Simulated_Humanoids) | Sports environments (football included) for SMPL humanoids | Tied to SMPL | Reward and task ideas for stage 3 |
| Video → motion: [GVHMR](https://zju3dv.github.io/gvhmr), [PromptHMR](https://arxiv.org/abs/2504.06397) | 3D motion from a phone video | Check licenses (output in SMPL) | **For the missing sprint clips**: record yourself or use our own video. `docs/licensing.md` already lists "own mocap (GVHMR)" as fit for commercial use; the code and model licenses still need confirming |
| Commercial football mocap packs, reviewed 2026-12-16: [AA Soccer Player Animations](https://marketplace.unity.com/packages/3d/animations/aa-soccer-player-animations-package-237656) (Unity, $67.99), [Reallusion Football Moves](https://www.reallusion.com/ContentStore/CTA/Pack/G3-Motions-FootballMoves), [MoCap Online](https://mocaponline.com/pages/ai-usage-permit), Fab packs | Real football mocap (passes, dribbles, tackles, shots) for games | Game use allowed, but **ML training is not**: the Unity Asset Store EULA 2.2.1.1(g) forbids training AI/ML models "without the express consent"; MoCap Online needs a separate case-by-case AI permit; Fab listings show "Allows usage with AI: No"; Reallusion terms not found | **Not usable as bought.** Only with the vendor's written consent for training |
| AI-training motion datasets, reviewed 2026-12-16: [Rokoko motion dataset](https://www.rokoko.com/mocap/motion-dataset) (10,000+ h), [Uthana studio dataset](https://uthana.com/data/studio-motion-dataset) (250+ h Vicon, "athletics and sports") | Licensed for commercial model training | By agreement only; no public price; football coverage unknown | **Possible later**, through a sales inquiry (Brandon's call). Rokoko's 12 free sports clips allow commercial game use but say nothing about training |
| [MESSI](https://arxiv.org/abs/2611.33011) (Nov 2026, [code](https://github.com/neu-3dvi/MESSI/)), reviewed 2026-12-16 | Physics-based football character control with multiple experts; data from Soccer-X, two commercial packs and GVHMR video | Code license not checked; its data includes sources we cannot use | **As a recipe for stage 3**, like SoccerBot. Confirms that own video through GVHMR is a used path |
| BONES-SEED (~142K motions) | The dataset NVIDIA pretrained the tracker on | Academics or startups < US$1M only | Still unused (decision pending, see `docs/licensing.md`) |

**What does not exist today** (search of 2026-11-25): a pretrained football model for the SOMA body, or
a football dataset with a commercial license and free download. Soccer-X is dropped for good (Brandon's decision,
2026-11-27): no special license will be requested.

### How it is monitored
Weekly, read-only review (~5 min): new papers and releases (arXiv, Hugging Face, NVlabs/ProtoMotions GitHub)
on trackers, sports datasets and video-to-motion, plus what is most commonly used for sports humanoids. One line is
added to the table above with date, license and whether it is useful. Nothing is downloaded without your license acceptance.

## 4. Results (2026-11-25 onward)

- **Soccer-X: dropped for licensing reasons.** The agreement (VDI, ShanghaiTech) can only be signed by permanent staff
  of an educational or research organization; companies and individuals don't qualify. It is non-commercial, forbids
  redistribution and is requested with a signed PDF by email. Brandon does not qualify.
- **E3 done.** Subnet us-east-1f applied (PR #16). g6.2xlarge spot costs ~$0.70 there vs ~$0.81-0.82.
- **E2 measured with the real pipeline** (run 2026-11-25-2153, 8-min preflight):

  | Type | GPU | s/epoch | Isaac startup | Spot today | Result |
  |---|---|---|---|---|---|
  | g6.2xlarge (previous) | L4, 8 vCPU, 32 GB | ~11 | ~13 min | $0.70-0.82 | baseline |
  | g6.xlarge | L4, 4 vCPU, 16 GB | ~11 (10 + 1) | ~12 min | $0.56-0.67 | **same speed, ~20% cheaper**; no out-of-memory |
  | g4dn.2xlarge | T4 | — | — | $0.26-0.28 | no spot capacity for 1 h; not measured |

  The daily run now tries g6.xlarge first, then g6.2xlarge and g4dn.2xlarge (PR #17). A later T4 test was reclaimed
  by AWS after 19 min (spot), so it stays unmeasured.
- **E1 (startup cache): done, small savings (PR #18).** It doesn't fit in the AMI: kernels compile on GPU and the AMI is
  built on CPU. It lives in S3 (11 MB per AMI+GPU). Measured in 2 short tests (2026-11-26, ~$0.60): **~1 min less per
  run** (24 → 23 min), not the ~10 estimated. Compiling wasn't the slow part. With the new timestamps, the ~13 min
  startup breaks down as:
  - ~6 s: download code, data and checkpoint.
  - **~5.5 min: Python reading the venv (28 GB) from a disk freshly created from the snapshot.** EBS fetches blocks from
    S3 the first time they are read (lazy loading).
  - ~1 min: open Isaac Sim.
  - ~4 min: build the physics and scene of 2048 environments (cannot be cached).
  - The rest: compiling (what the cache now removes).
- **E7 (cold disk): paper investigation (2026-11-26).** The ~5.5 min before Isaac opens are Python reading the venv
  from a disk freshly created from the AMI snapshot. Each block is fetched from S3 the first time it is read, and
  Python reads thousands of small files one by one.

  | Option | Possible savings | Cost | Verdict |
  |---|---|---|---|
  | EBS volume initialization rate (100–300 MiB/s, set in the launch template) | up to ~5 min (~$0.05 on g6.xlarge) | Billed per GiB of snapshot written at each startup. Confirmed with the account (2026-11-27): 99 GiB written at $0.0024–0.0036/GiB = **$0.24–0.36 per run**, and at 200 MiB/s it takes ~8.5 min to fill the disk | **Dropped: costs ~5× what it saves** |
  | Fast Snapshot Restore | same | Billed per hour and per zone even without runs (hundreds of $/month) | Dropped |
  | More gp3 throughput (125 → 500 MB/s) | uncertain: the bottleneck seems to be the S3 fetch, not the disk | ~$0.03 per run | Not without measuring first |
  | **Read in parallel only the files Isaac uses at startup.** List captured once with `strace`; at startup, `xargs -P 64 cat` while the data downloads | Estimated 3–4 min (hides the per-block wait with 64 concurrent reads) | $0 per run; one short test to capture the list and another to measure (~$0.60 total) | **Recommended** |
  | Slim down the venv | little: only what is read matters, not what it occupies | hours of work | Not now |

- **E7 (parallel read): done and measured (2026-11-27, PR 18, ~$0.60).** The first run on a new AMI records the
  `/opt` and `/usr` files read at startup (15,758 files, 7.5 GB) and uploads the list to
  `checkpoints/cache/startup/<AMI>-files.txt`. Later runs read them 64 at a time in the background from the first
  second. Without the list, it starts as before.

  | Test | Type | Python until Isaac opens |
  |---|---|---|
  | No list (records the list) | g6.xlarge | 5:36 |
  | With parallel read | g6.2xlarge (no g6.xlarge capacity) | **3:05** |

  **Savings: ~2.5 min per run (~$0.03 on g6.xlarge), free.** Together with E1, ~3.5 min. The read finishes 6 min
  after starting, while Isaac is already building the scene, so it doesn't get in the way. What stays slow is building
  the physics of 2048 environments (~4 min). Caveat: the two tests ran on different types; before, g6.2xlarge without
  the list measured 5:26–5:41, same as g6.xlarge.

- **E4 (internal evaluations): done (2026-11-27).** Every 60 epochs instead of 40: a 35-min run gets 2
  evaluations instead of 3, and the ~3.3 freed minutes go to training (~19 more epochs, ~+14%, same cost). Evaluating
  only the 88 measured clips was dropped: each evaluation also adjusts how much each clip is practiced (failing ones are
  sampled more), and the 120 training-only clips would stop being adjusted. Cost: early stop arrives at epoch 120
  instead of 80.

## 5. Pending decisions for you
None right now.
