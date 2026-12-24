# Every command that touches AWS goes through check-account first.
export AWS_PROFILE := humanoid
export AWS_REGION := us-east-1

.PHONY: help setup login check-account scan hooks ami ami-validate ami-cleanup ami-kill-build local-env soma-mujoco-eval checklist preflight demo demo-model ue-ami ue-start ue-connect ue-stop ue-status

help:
	@echo "make setup          - any new computer: installs the tools, configures AWS SSO and signs in (ADMIN=1: + Terraform, Packer)"
	@echo "make login          - SSO sign-in (humanoid profile)"
	@echo "make check-account  - verifies the profile points to the project account"
	@echo "make scan           - scans the whole history for secrets with gitleaks"
	@echo "make hooks          - installs the gitleaks pre-commit hook"
	@echo "make ami-validate   - validates the Packer template"
	@echo "make ami            - builds the training AMI (~\$$0.20 per build)"
	@echo "make ami-cleanup    - deletes old AMIs and their snapshots (keeps the latest)"
	@echo "make local-env      - installs the single local environment (Phase 0 + ProtoMotions/MuJoCo)"
	@echo "make soma-mujoco-eval - evaluates the Anatomical SOMA tracker in MuJoCo, on the Mac"
	@echo "make checklist        - measures each clip 5 times in MuJoCo and updates docs/skills_checklist.md"
	@echo "make preflight        - pre-flight check (\$$0), required before a GPU run with changes"
	@echo "make demo-model       - downloads the approved model to data/approved/ (~110 MB, ~\$$0.01)"
	@echo "make ue-ami           - builds the Unreal workstation AMI (~\$$0.10 per build)"
	@echo "make ue-start         - starts an Unreal session on a spot GPU (~\$$0.26/h, ends by itself after 4 h or 30 min idle)"
	@echo "make ue-connect       - opens the Unreal desktop in the browser (SSM tunnel, no open ports)"
	@echo "make ue-stop          - ends the session (the data volume with Unreal and the project stays)"
	@echo "make ue-status        - session, data volume and today's spend"
	@echo "make demo             - interactive demo: number keys make the humanoid walk, run, jump, kick (MuJoCo viewer)"

setup:
	ADMIN=$(ADMIN) ./scripts/setup-client.sh

login:
	aws sso login --profile $(AWS_PROFILE)

check-account:
	@./scripts/check-aws-account.sh

scan:
	gitleaks git --redact --verbose .

hooks:
	@cp scripts/pre-commit.sh .git/hooks/pre-commit && chmod +x .git/hooks/pre-commit
	@echo "Pre-commit hook installed (gitleaks)."

ami-validate:
	cd infra/packer && packer init . && packer fmt -check . && packer validate .

# PACKER_FLAGS=-on-error=abort keeps the instance alive on failure, to debug via SSM.
# It costs money while running! Terminate it when done (make ami-kill-build).
PACKER_FLAGS ?=

ami: check-account ami-validate
	@command -v session-manager-plugin >/dev/null || { echo "Missing session-manager-plugin: brew install --cask session-manager-plugin"; exit 1; }
	cd infra/packer && packer build -timestamp-ui $(PACKER_FLAGS) .

ami-kill-build: check-account
	@ids=$$(aws ec2 describe-instances --filters Name=tag:Name,Values=humanoid-packer-build Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text); \
	if [ -n "$$ids" ]; then aws ec2 terminate-instances --instance-ids $$ids --query 'TerminatingInstances[].InstanceId' --output text; else echo "No live build instances."; fi

ami-cleanup: check-account
	./infra/packer/scripts/cleanup-old-amis.sh 1

local-env:
	cd phase0_basics && UV_HTTP_TIMEOUT=60 UV_HTTP_RETRIES=5 uv sync --python 3.12 --group protomotions

soma-mujoco-eval:
	./scripts/soma-mujoco-eval.sh

# Full measurement (~20 min on the Mac) + checklist. CHECKPOINT=... to measure our own tracker (Phase 3b).
CHECKLIST_LABEL ?= Pretrained NVIDIA tracker, no fine-tuning
checklist:
	REPEATS=5 WORKERS=10 phase0_basics/.venv/bin/python retarget/eval_repeat.py repeat_latest
	phase0_basics/.venv/bin/python retarget/update_checklist.py data/cmu_motions/repeat_latest.json "$(CHECKLIST_LABEL)"

preflight:
	./scripts/preflight.sh

# Interactive demo (roadmap M2). The MuJoCo viewer on macOS needs mjpython.
demo-model: check-account
	aws s3 sync s3://humanoid-artifacts-611606529792/checkpoints/3b/approved/ data/approved/ \
	  --exclude "last.ckpt" --exclude "lightning_logs/*" --exclude "__pycache__/*" --only-show-errors
	aws s3 cp s3://humanoid-artifacts-611606529792/checkpoints/3b/approved.json data/approved/approved.json --only-show-errors
	@cat data/approved/approved.json

demo:
	phase0_basics/.venv/bin/mjpython retarget/demo_play.py

# Unreal workstation (docs/ue_workstation.md): spot GPU per session + persistent data volume.
ue-ami: check-account
	@command -v session-manager-plugin >/dev/null || { echo "Missing session-manager-plugin: brew install --cask session-manager-plugin"; exit 1; }
	cd infra/packer/ue && packer init . && packer validate . && packer build -timestamp-ui $(PACKER_FLAGS) .

ue-start:
	./scripts/ue.sh start $(TYPE)

ue-connect:
	./scripts/ue.sh connect

ue-stop:
	./scripts/ue.sh stop

ue-status:
	./scripts/ue.sh status
