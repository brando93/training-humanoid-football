#!/usr/bin/env bash
# Verifies that the active credentials point to the project's personal account.
# Prevents using a work profile by mistake. Called by the Makefile and the infra scripts.
set -euo pipefail

EXPECTED_ACCOUNT="611606529792"
PROFILE="${AWS_PROFILE:-humanoid}"
PROF=(--profile "$PROFILE")
# In GitHub Actions credentials come from OIDC (no profile); the account is still verified.
[[ "${GITHUB_ACTIONS:-}" == "true" ]] && { PROF=(); PROFILE="oidc"; }

if ! actual="$(aws sts get-caller-identity "${PROF[@]}" --query Account --output text 2>/dev/null)"; then
  echo "ERROR: no valid session for profile '$PROFILE'." >&2
  echo "Run: aws sso login --profile $PROFILE" >&2
  exit 1
fi

if [[ "$actual" != "$EXPECTED_ACCOUNT" ]]; then
  echo "ERROR: profile '$PROFILE' points to account $actual, not $EXPECTED_ACCOUNT. Aborting." >&2
  exit 1
fi

echo "OK: profile '$PROFILE' -> account $actual"
