# data/

This folder is ignored by git, except for this file.

Motion data lives in the project's private S3 bucket (`s3://humanoid-artifacts-611606529792/data/`)
and is downloaded on the training instance. It is never committed to the repo.

| Source | License | Notes |
|---|---|---|
| CMU Motion Capture clips (retargeted to SOMA) | Free use ("may be copied, modified, or redistributed without permission") | The current training and measurement set |
| ProtoMotions sample clips (`*_soma*_mini.pt`) | NVIDIA / ProtoMotions | Ship with the repo; used only for local evaluation |
| BONES-SEED (Hugging Face, gated, ~114 GB) | Bones Studio's own license | Not used (eligibility, see `docs/licensing.md`) |
| Our own football clips (video → GVHMR) | Ours | Safe route for a commercial game |
| AMASS / SMPL | Non-commercial | Not used |
