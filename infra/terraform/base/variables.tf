variable "account_id" {
  description = "The project's personal AWS account. The provider refuses to operate in any other."
  type        = string
  default     = "611606529792"
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "github_repo" {
  description = "Repository (owner/name) trusted by the OIDC roles."
  type        = string
  default     = "brando93/training-humanoid-football"
}

# The repo uses immutable OIDC subjects: the `sub` claim includes the numeric IDs
# of the owner and the repo, so a renamed repo or one recreated with the same name does not match.
# See: gh api repos/brando93/training-humanoid-football/actions/oidc/customization/sub
variable "github_sub_prefix" {
  description = "Prefix of the sub claim of this repo's OIDC tokens."
  type        = string
  default     = "repo:brando93@45773752/training-humanoid-football@1467320856"
}
