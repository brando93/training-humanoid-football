# Unreal Engine workstation: a Linux GPU spot instance that dies after each session, plus a persistent
# data volume that keeps Unreal Engine, the Fab plugin and the project between sessions.
#
# Fixed cost: the data volume (gp3, ~$0.08/GB-month: 200 GB ~ $16/month) + the AMI snapshot (~$2-3/month).
# Per session: spot g4dn.2xlarge (T4, 8 vCPU, 32 GB) ~$0.26/h, plus its 60 GB root disk while it runs.
#
# Spend safeguards (same as the trainer):
#   - one-time spot, TERMINATED if AWS reclaims it; shutting down from inside = terminate;
#   - forced shutdown after `ue_max_runtime_minutes` and after `ue_idle_minutes` without a viewer connected;
#   - the cost guard Lambda also enforces the MaxRunMin tag and the daily/monthly caps.
# Access: NO inbound ports. The desktop (Amazon DCV) is reached through an SSM port-forwarding tunnel
# (`make ue-connect`), so only someone with the humanoid AWS credentials can open it.
# The AMI is resolved at launch (scripts/ue.sh), so this file plans even before the first `make ue-ami`.

variable "ue_az" {
  description = "Zone of the persistent data volume; the instance must launch in the same zone."
  type        = string
  default     = "us-east-1a"
}

variable "ue_volume_gb" {
  description = "Size of the persistent data volume (Unreal Engine ~60-80 GB + caches + projects)."
  type        = number
  default     = 200
}

variable "ue_max_runtime_minutes" {
  description = "Forced shutdown (and termination) of each session after this time."
  type        = number
  default     = 240
}

variable "ue_idle_minutes" {
  description = "Shutdown after this long with no viewer connected to the desktop."
  type        = number
  default     = 30
}

resource "aws_ebs_volume" "ue_data" {
  availability_zone = var.ue_az
  size              = var.ue_volume_gb
  type              = "gp3"
  encrypted         = true
  tags              = { Name = "humanoid-ue-data" }

  # Holds Unreal Engine and the project: never destroyed by a plan.
  lifecycle {
    prevent_destroy = true
  }
}

# Read by the instance at boot to find its volume (standard parameters are free).
resource "aws_ssm_parameter" "ue_volume_id" {
  name  = "/humanoid/ue/volume_id"
  type  = "String"
  value = aws_ebs_volume.ue_data.id
}

resource "aws_iam_role" "ue" {
  name               = "humanoid-ue"
  description        = "Unreal Engine workstation (spot GPU)"
  assume_role_policy = data.aws_iam_policy_document.ec2_trust.json
}

data "aws_iam_policy_document" "ue" {
  statement {
    sid       = "AttachOwnDataVolume"
    actions   = ["ec2:AttachVolume"]
    resources = [aws_ebs_volume.ue_data.arn]
  }

  statement {
    sid       = "AttachToWorkstationOnly"
    actions   = ["ec2:AttachVolume"]
    resources = ["arn:aws:ec2:${var.region}:${var.account_id}:instance/*"]
    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Name"
      values   = ["humanoid-ue"]
    }
  }

  statement {
    sid       = "DescribeVolumes"
    actions   = ["ec2:DescribeVolumes"]
    resources = ["*"]
  }

  statement {
    sid       = "ReadOwnParameters"
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.region}:${var.account_id}:parameter/humanoid/ue/*"]
  }

  # Amazon DCV is free on EC2; the server checks its license in this AWS-owned bucket.
  statement {
    sid       = "DcvLicense"
    actions   = ["s3:GetObject"]
    resources = ["arn:aws:s3:::dcv-license.${var.region}/*"]
  }

  statement {
    sid       = "ListOwnPrefixes"
    actions   = ["s3:ListBucket"]
    resources = [local.artifacts_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["code/*", "data/*", "reports/ue/*"]
    }
  }

  statement {
    sid       = "ReadCodeAndData"
    actions   = ["s3:GetObject"]
    resources = ["${local.artifacts_arn}/code/*", "${local.artifacts_arn}/data/*"]
  }

  statement {
    sid       = "WriteUnrealReports"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:AbortMultipartUpload"]
    resources = ["${local.artifacts_arn}/reports/ue/*"]
  }
}

resource "aws_iam_role_policy" "ue" {
  name   = "humanoid-ue"
  role   = aws_iam_role.ue.id
  policy = data.aws_iam_policy_document.ue.json
}

resource "aws_iam_role_policy_attachment" "ue_ssm" {
  role       = aws_iam_role.ue.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ue" {
  name = "humanoid-ue"
  role = aws_iam_role.ue.name
}

resource "aws_launch_template" "ue" {
  name                                 = "humanoid-ue"
  description                          = "Unreal workstation: spot GPU, SSM only, persistent data volume"
  instance_initiated_shutdown_behavior = "terminate"
  update_default_version               = true
  ebs_optimized                        = true

  iam_instance_profile {
    name = aws_iam_instance_profile.ue.name
  }

  network_interfaces {
    associate_public_ip_address = true # internet via the IGW (downloads); accepts no inbound
    security_groups             = [aws_security_group.trainer.id]
    delete_on_termination       = true
  }

  instance_market_options {
    market_type = "spot"
    spot_options {
      spot_instance_type             = "one-time"
      instance_interruption_behavior = "terminate"
    }
  }

  # Root disk only: system + drivers, recreated from the AMI every session.
  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = 60
      volume_type           = "gp3"
      delete_on_termination = true
      encrypted             = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
    instance_metadata_tags      = "enabled" # the boot script reads its limits from the tags
  }

  monitoring {
    enabled = false
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name      = "humanoid-ue", Project = "humanoid",
      MaxRunMin = tostring(var.ue_max_runtime_minutes),
      IdleMin   = tostring(var.ue_idle_minutes),
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "humanoid-ue-root", Project = "humanoid" }
  }

  tag_specifications {
    resource_type = "spot-instances-request"
    tags          = { Name = "humanoid-ue", Project = "humanoid" }
  }
}

output "ue_data_volume_id" {
  value = aws_ebs_volume.ue_data.id
}
