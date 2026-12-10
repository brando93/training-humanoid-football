#!/usr/bin/env bash
# Pre-commit hook: blocks the commit if gitleaks finds a secret in the staged changes.
# Install with: make hooks
set -euo pipefail

if ! command -v gitleaks >/dev/null 2>&1; then
  echo "gitleaks is not installed. Install it with: brew install gitleaks" >&2
  exit 1
fi

gitleaks git --staged --redact --no-banner
