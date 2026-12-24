#!/usr/bin/env bash
# One command to use this project from any computer (macOS or Linux; on Windows use WSL Ubuntu).
# Installs the client tools, configures the AWS SSO profile `humanoid` and signs in.
# Nothing secret is stored: the SSO sign-in happens in the browser and its token expires by itself.
#
# Usage: make setup            (or ./scripts/setup-client.sh)
#        make setup ADMIN=1    also installs Terraform and Packer (only needed to change the infrastructure)
set -euo pipefail
ADMIN="${ADMIN:-0}"
log() { echo "==> $*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "$(uname -s)" in
Darwin)
  have brew || { echo "Install Homebrew first: https://brew.sh" >&2; exit 1; }
  log "Client tools (Homebrew)"
  for f in awscli jq git make; do brew list "$f" >/dev/null 2>&1 || brew install "$f"; done
  brew list --cask session-manager-plugin >/dev/null 2>&1 || brew install --cask session-manager-plugin
  if [[ "$ADMIN" == "1" ]]; then
    brew tap hashicorp/tap >/dev/null
    for f in hashicorp/tap/terraform hashicorp/tap/packer shellcheck gitleaks; do brew list "${f##*/}" >/dev/null 2>&1 || brew install "$f"; done
  fi
  ;;
Linux)
  have apt-get || { echo "Only Debian/Ubuntu (and WSL Ubuntu) are automated; install the tools by hand." >&2; exit 1; }
  log "Client tools (apt)"
  sudo apt-get update -y
  sudo apt-get install -y curl unzip jq git make
  if ! have aws; then
    curl -sSfL -o /tmp/awscliv2.zip "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip"
    unzip -q -o /tmp/awscliv2.zip -d /tmp && sudo /tmp/aws/install --update && rm -rf /tmp/aws /tmp/awscliv2.zip
  fi
  if ! have session-manager-plugin; then
    arch=$([[ "$(uname -m)" == "aarch64" ]] && echo ubuntu_arm64 || echo ubuntu_64bit)
    curl -sSfL -o /tmp/smp.deb "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/$arch/session-manager-plugin.deb"
    sudo apt-get install -y /tmp/smp.deb && rm -f /tmp/smp.deb
  fi
  if [[ "$ADMIN" == "1" ]]; then
    curl -fsSL https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor --yes -o /usr/share/keyrings/hashicorp.gpg
    # shellcheck disable=SC1091
    echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(. /etc/os-release && echo "$VERSION_CODENAME") main" \
      | sudo tee /etc/apt/sources.list.d/hashicorp.list >/dev/null
    sudo apt-get update -y && sudo apt-get install -y terraform packer shellcheck
  fi
  ;;
*) echo "Unsupported system: $(uname -s). On Windows, run this inside WSL (Ubuntu)." >&2; exit 1 ;;
esac

log "AWS profile 'humanoid' (SSO, no keys)"
mkdir -p ~/.aws && touch ~/.aws/config
if ! grep -q '^\[profile humanoid\]' ~/.aws/config; then
  cat >> ~/.aws/config <<'CFG'

[profile humanoid]
sso_session = humanoid
sso_account_id = 611606529792
sso_role_name = AdministratorAccess
region = us-east-1
output = json

[sso-session humanoid]
sso_start_url = https://ssoins-7223f69484769328.portal.us-east-1.app.aws
sso_region = us-east-1
sso_registration_scopes = sso:account:access
CFG
  echo "Added to ~/.aws/config"
else
  echo "Already in ~/.aws/config"
fi

log "Sign in (opens the browser)"
aws sso login --profile humanoid
"$(dirname "$0")/check-aws-account.sh"

log "Ready"
echo "Unreal session:  make ue-start   then   make ue-connect   (desktop at https://localhost:8443)"
echo "End it:          make ue-stop    (or it ends by itself after 30 min with nobody connected)"
