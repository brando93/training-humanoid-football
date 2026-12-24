# Daily snapshots of the Unreal data volume (Unreal Engine + projects), keeping the last 3.
# Snapshots are incremental and do not belong to any single zone: they protect the project if the volume is lost
# and allow recreating the volume in another zone when us-east-1a has no GPU capacity.
# Cost: ~$0.05/GB-month of used data (~80-125 GB now -> ~$4-6/month) plus small daily increments.

resource "aws_iam_role" "dlm" {
  name        = "humanoid-dlm"
  description = "Data Lifecycle Manager: snapshots of the Unreal data volume"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "dlm.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "dlm" {
  role       = aws_iam_role.dlm.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSDataLifecycleManagerServiceRole"
}

resource "aws_dlm_lifecycle_policy" "ue_data" {
  description        = "humanoid-ue-data daily snapshots - keep 3"
  execution_role_arn = aws_iam_role.dlm.arn
  state              = "ENABLED"

  policy_details {
    resource_types = ["VOLUME"]
    target_tags    = { Name = "humanoid-ue-data" }

    schedule {
      name = "daily"
      create_rule {
        interval      = 24
        interval_unit = "HOURS"
        times         = ["09:00"] # UTC = 03:00 in Costa Rica, when nobody works
      }
      retain_rule {
        count = 3
      }
      tags_to_add = { Project = "humanoid", Name = "humanoid-ue-data-daily" }
      copy_tags   = false
    }
  }
}
