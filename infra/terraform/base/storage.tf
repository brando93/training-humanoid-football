# A single bucket for all project artifacts, split by prefix:
#   code/latest.tar.gz        code published by GitHub Actions (overwritten on every merge)
#   code/releases/<sha>.tar.gz code history (expires after 30 days)
#   data/                     licensed mocap and our own clips: does not expire
#   checkpoints/latest/       latest checkpoint of each experiment: does not expire
#   checkpoints/history/      intermediate checkpoints (expire after 14 days)
#   reports/                  daily reports: metrics, charts, HTML (expire after 180 days)
#   reports/videos/           demo videos (expire after 45 days)
#   logs/                     run logs (expire after 30 days)
#
# No versioning (it would double the checkpoint cost) and SSE-S3 encryption (free).
# Cost: $0.023 per GB per month. With the expirations it should stay under ~30 GB (~$0.70/month).

resource "aws_s3_bucket" "artifacts" {
  bucket = "humanoid-artifacts-${var.account_id}"
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.artifacts.arn, "${aws_s3_bucket.artifacts.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
}

locals {
  expirations = {
    "code-releases"       = { prefix = "code/releases/", days = 30 }
    "checkpoints-history" = { prefix = "checkpoints/history/", days = 14 }
    "report-videos"       = { prefix = "reports/videos/", days = 45 }
    "reports"             = { prefix = "reports/", days = 180 }
    "logs"                = { prefix = "logs/", days = 30 }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "artifacts" {
  bucket = aws_s3_bucket.artifacts.id

  dynamic "rule" {
    for_each = local.expirations
    content {
      id     = rule.key
      status = "Enabled"
      filter {
        prefix = rule.value.prefix
      }
      expiration {
        days = rule.value.days
      }
    }
  }

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
}

output "artifacts_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}
