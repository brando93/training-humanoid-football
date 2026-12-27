# Unreal workstation on AWS (Windows)

A Windows GPU **spot** instance that lives only during a session, plus a **persistent data volume** (`U:`) that
keeps Unreal Engine (installed with the Epic Games Launcher) and the projects. Nothing runs on the local computer
except a browser tab.

**Why Windows** (2026-12-26): the first workstation was Linux. Unreal runs there, but the Epic Games Launcher, Fab
"complete projects" such as the **Game Animation Sample**, and many marketplace plugins exist only for Windows/Mac.
The editor workstation is therefore Windows; the headless physics training stays on Linux (the trainer), and the two
exchange clips and models through S3.

| Piece | What it is | Cost |
|---|---|---|
| Data volume `humanoid-ue-data` | 150 GB gp3 NTFS in us-east-1a (`U:`), never destroyed by Terraform | ~$12/month |
| AMI `humanoid-ue-win-*` | Windows Server 2022 + NVIDIA GRID driver + Amazon DCV + Firefox (no Unreal) | ~$3/month (latest only) |
| Session | Spot g4dn.2xlarge / g4dn.xlarge with Windows (license included) + 80 GB root disk | ~$0.45-0.75/h while it runs |
| Backups | Daily snapshot of the data volume, last 3 kept | ~$4-6/month |

Estimate: 20 h of sessions per month ~ $10-15, so ~$30-35/month in total. `make ue-start` prints the current
spot price and the cost guard records every session.

**Safeguards:** one-time spot terminated on interruption; shutdown = terminate; forced shutdown after 4 h
(`MaxRunMin` tag, also enforced by the cost guard Lambda) and after 30 min with nobody connected (`IdleMin`);
daily $3 / monthly $45 caps of the cost guard still apply. No inbound ports: the desktop is reached through an
SSM port-forwarding tunnel, so only someone with the `humanoid` AWS credentials can open it. Inside, Windows logs
on automatically as the local user `humanoid` (random password set at build time, never shown); that is the same
trust model as before: whoever can open the SSM tunnel can use the desktop.

## From any computer
Everything lives in GitHub (code, infrastructure, docs) and AWS (the machine, Unreal and the projects on `U:`).
On a new Mac or Linux computer (Windows: inside WSL Ubuntu):

```bash
git clone https://github.com/brando93/training-humanoid-football && cd training-humanoid-football && make setup
```

`make setup` installs the AWS CLI, the Session Manager plugin, jq and make, adds the `humanoid` SSO profile to
`~/.aws/config` (no keys) and signs in through the browser. Then `make ue-start` and `make ue-connect`.
`make setup ADMIN=1` also installs Terraform, needed only to change the infrastructure.

## Backups
Data Lifecycle Manager snapshots the data volume every day at 09:00 UTC and keeps the last 3
(`infra/terraform/base/ue_backups.tf`). To restore, create a volume from the latest `humanoid-ue-data-daily`
snapshot (in any zone) and point `/humanoid/ue/volume_id` to it. Never point that parameter at a Linux (ext4)
volume: Windows sees it as empty and the boot task would format it.

## One-time setup
1. Merge the PR, `make login`, and apply Terraform yourself (`infra/terraform/base`): it removes the Linux data
   volume and creates the Windows one (`humanoid-ue-data`, 150 GB), updates the `humanoid-ue` role and launch
   template, and `/humanoid/ue/volume_id`.
2. `make ue-ami` (~1 h on an on-demand g4dn.xlarge, ~$0.60-0.90): `infra/ue-windows/build-ami.sh` provisions a
   Windows Server 2022 instance through SSM, reboots it, checks GPU + DCV, creates the AMI and terminates it.
3. `make ue-start`, then `make ue-connect`: the desktop opens in the browser at https://localhost:8443
   (accept the self-signed certificate).
4. On the remote desktop, run **EpicGamesLauncherInstaller.msi** (on the desktop), sign in with your Epic account
   and accept Epic's license yourself.
5. In the launcher: Settings → default install location `U:\Epic`; Unreal Engine → Library → install the latest
   **Unreal Engine 5.x** into `U:\Epic`.
6. Fab / Library → **Game Animation Sample** → Create Project → `U:\projects`. Open it; the first open compiles
   shaders for a long time (once; the cache stays on `U:`).

From then on every session is `make ue-start` + `make ue-connect`, and Claude works on the same machine through SSM
(PowerShell: scripts, measurements, headless runs).

## Daily use
- `make ue-status`: live session, data volume, today's spend.
- `make ue-stop`: ends the session (save in Unreal first). Unsaved editor work is lost if the instance dies;
  Unreal's autosave limits that to a few minutes.
- `make ue-start` tries g4dn.2xlarge, g4dn.xlarge, g6.xlarge, g5.xlarge in the volume's zone (us-east-1a).
  Other types: `./scripts/ue.sh start g6.2xlarge`.
- Long jobs that must not be cut by the idle shutdown create `C:\ProgramData\humanoid-ue\busy` and delete it at
  the end. Boot log: `C:\humanoid-ue\boot.log`.
