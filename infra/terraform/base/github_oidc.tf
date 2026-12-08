# GitHub Actions gets temporary AWS credentials without any stored key.
# Each role trusts only this repo and one specific branch or event.

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# Test role: no permissions attached. It only proves that OIDC works
# (sts:GetCallerIdentity needs no permissions). Only a workflow on main can assume it.
data "aws_iam_policy_document" "smoke_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${var.github_sub_prefix}:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_smoke" {
  name                 = "humanoid-gha-smoke"
  description          = "Prueba de OIDC desde GitHub Actions. Sin permisos."
  assume_role_policy   = data.aws_iam_policy_document.smoke_trust.json
  max_session_duration = 3600
}

output "github_smoke_role_arn" {
  value = aws_iam_role.github_smoke.arn
}
