# Unreal workstation on AWS

A Linux GPU **spot** instance that lives only during a session, plus a **persistent data volume** (`/ue`) that keeps
Unreal Engine, the Fab plugin and the projects. Nothing runs on the Mac except a browser tab.

| Piece | What it is | Cost |
|---|---|---|
| Data volume `humanoid-ue-data` | 200 GB gp3 in us-east-1a, never destroyed by Terraform | ~$16/month |
| AMI `humanoid-ue-*` | Ubuntu 24.04 + NVIDIA driver + XFCE + Amazon DCV (no Unreal) | ~$4/month (~75 GB, latest only) |
| Session | Spot g4dn.2xlarge (T4, 8 vCPU, 32 GB) + 80 GB root disk | ~$0.26/h while it runs |

Estimate: 20 h of sessions per month ~ $5, so ~$25/month in total. Prices are re-checked by `make ue-start`
(it prints the current spot price) and the cost guard records every session.

**Safeguards:** one-time spot terminated on interruption; shutdown = terminate; forced shutdown after 4 h
(`MaxRunMin` tag, also enforced by the cost guard Lambda) and after 30 min with nobody connected (`IdleMin`);
daily $3 / monthly $45 caps of the cost guard still apply. No inbound ports: the desktop is reached through an
SSM port-forwarding tunnel, so only someone with the `humanoid` AWS credentials can open it.

## From any computer
Everything lives in GitHub (code, infrastructure, docs) and AWS (the machine, Unreal and the project on `/ue`).
On a new Mac or Linux computer (Windows: inside WSL Ubuntu):

```bash
git clone https://github.com/brando93/training-humanoid-football && cd training-humanoid-football && make setup
```

`make setup` installs the AWS CLI, the Session Manager plugin, jq and make, adds the `humanoid` SSO profile to
`~/.aws/config` (no keys) and signs in through the browser. Then `make ue-start` and `make ue-connect`.
`make setup ADMIN=1` also installs Terraform and Packer, needed only to change the infrastructure.

## Backups
Data Lifecycle Manager snapshots the data volume every day at 09:00 UTC and keeps the last 3
(`infra/terraform/base/ue_backups.tf`, ~$4-6/month). To restore, create a volume from the latest
`humanoid-ue-data-daily` snapshot (in any zone) and point `/humanoid/ue/volume_id` to it.

## One-time setup (done 2026-12-24)
1. Merge the PR, then `make login` and apply Terraform yourself (`infra/terraform/base`): it creates the data volume,
   the `humanoid-ue` role and launch template, and the `/humanoid/ue/volume_id` parameter.
2. `make ue-ami` (~20 min on a CPU spot, ~$0.10).
3. `make ue-start`, then `make ue-connect`: the desktop opens in the browser at https://localhost:8443
   (accept the self-signed certificate).
4. In the remote desktop, Firefox → https://www.unrealengine.com/linux: sign in with your Epic account (you accept
   Epic's license), download **Unreal Engine 5.8 for Linux** and the **Fab plugin for Linux** into `/ue`.
5. In the remote terminal: unzip Unreal into `/ue/UnrealEngine` and the Fab plugin into
   `/ue/UnrealEngine/Engine/Plugins/Marketplace/`, then run `/ue/UnrealEngine/Engine/Binaries/Linux/UnrealEditor`.
6. In the editor: Window → Fab → add the **Game Animation Sample** and create the project in `/ue/projects/`.
   The first open compiles shaders for a long time; that is normal and happens only once (the cache stays on `/ue`).

From then on every session is `make ue-start` + `make ue-connect`, and Claude works on the same machine
through SSM (scripts, measurements, headless runs).

## Daily use
- `make ue-status`: live session, data volume, today's spend.
- `make ue-stop`: ends the session (save in Unreal first). Unsaved editor work is lost if the instance dies;
  Unreal's autosave and the project repo limit that to a few minutes.
- `make ue-start` tries g4dn.2xlarge, then g4dn.xlarge (4 vCPU, 16 GB, ~$0.26/h) in the volume's zone (us-east-1a).
  Other types: `./scripts/ue.sh start g6.2xlarge`. On 2026-12-24 us-east-1a had no g4dn.2xlarge spot capacity.
