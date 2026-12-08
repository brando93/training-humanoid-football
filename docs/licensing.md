# Licenses and acceptances

## NVIDIA Isaac Sim EULA (accepted by Brandon, never by the agent)
Isaac Sim asks for its license to be accepted the first time it starts. The AMI does **not** accept it at build time.

1. After the first AMI build, the agent extracts the license text from the installed package
   and shows it to you (or read it in the official Isaac Sim documentation).
2. If you agree, store your acceptance (a command for you, not for the agent):
   ```bash
   aws ssm put-parameter --name /humanoid/isaacsim/eula_accepted --type String --value yes --profile humanoid
   ```
3. `/opt/humanoid/env.sh` on the instance only exports `OMNI_KIT_ACCEPT_EULA=YES` when that parameter is `yes`.
   To withdraw the acceptance: `aws ssm delete-parameter --name /humanoid/isaacsim/eula_accepted --profile humanoid`.

### What it means for this project (our own summary, not a substitute for reading the text)
The Isaac Sim 6.0.0.1 license is the **NVIDIA Omniverse License Agreement** (file `isaacsim/LICENSE.txt`
in the `isaacsim-kernel` package). Points that affect us:
- An individual may use it **for commercial purposes too**, collaborating with at most one other person
  without buying subscription licenses.
- Isaac Sim **may not be redistributed** (including copies in public repositories). Therefore:
  - the `humanoid-trainer-*` AMI must stay **private** (never share it or make it public);
  - the repo contains no Isaac Sim files.
- What we produce with it (videos, captures, our own models and assets) may be distributed. Trained
  policies run in the game on MuJoCo, **with no Isaac Sim inside the game**.
- Reverse engineering and removing copyright notices are not allowed.

## Components and use in a commercial game

| Component | License | Commercial game? |
|---|---|---|
| ProtoMotions, MuJoCo, SOMA-X (code) | Apache-2.0 | Yes |
| Isaac Lab | BSD-3 (code); Isaac Sim under its own EULA | Used only for training, not shipped in the game |
| NVIDIA checkpoints (tracker, GPC prior) | NVIDIA Open Model License | Appears so, with license notice and guardrails. **Verify the full text** |
| BONES-SEED (raw dataset) | Bones Studio's own license | **Eligible users only**: (i) non-profit academic institutions, excluding anyone working for a commercial company, or (ii) *Qualifying Startup* = commercial company with < US$1M annual revenue. An individual without a company is not covered. See note below |
| AMASS / SMPL | Non-commercial | No: not used |
| Own mocap (GVHMR) | Ours | Yes |
| Unreal Engine 5 | Epic EULA | Free up to US$1M gross revenue per product; 5% after that |

For a prototype and portfolio everything works. Before selling: confirm the NVIDIA Open Model License,
get a commercial BONES-SEED license or retrain on our own mocap.
This is not legal advice.

## Note on BONES-SEED (2026-11-22)
Reading the license (`third_party/bones-seed/LICENSE.md`, public) revealed an **eligibility clause**:
anyone who is neither an Academic User nor a *Qualifying Startup* receives no rights and must not access, download or
use the dataset. Brandon is an individual employed by a commercial company, so he is probably **not
eligible** unless he acts through a company of his own with < US$1M revenue. Hugging Face returned 403
(access not approved): **no dataset data was downloaded**, only the public license and README.
Decision pending from Brandon. Until then raw BONES-SEED is not used.

- The NVIDIA checkpoints (trained on BONES-SEED) are used under the NVIDIA Open Model License; their model card
  states that license grants no rights over the training data.
- The sample clips `*_bones_seed_mini.pt` shipped in the ProtoMotions repo derive from BONES-SEED; their
  terms are unclear. They were used only for local evaluation.
