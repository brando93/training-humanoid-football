# Launch template for the GPU training instance (stage I4).
# Fixed cost: $0. You only pay while an instance launched from it is running
# (spot ~$0.23/h g4dn.2xlarge, ~$0.70/h g6.2xlarge) plus its gp3 disk (~$0.016/h for 150 GB).
#
# Spend safeguards:
#   - one-time spot, TERMINATED (not stopped) if AWS reclaims it;
#   - shutting down from inside = terminate (instance_initiated_shutdown_behavior);
#   - user data schedules a forced shutdown `max_runtime_minutes` after boot;
#   - the disk is deleted on termination.
# The instance type is chosen at launch (not pinned here).

variable "max_runtime_minutes" {
  description = "Forced shutdown (and therefore termination) of each instance after this time."
  type        = number
  default     = 90
}

# The latest private AMI built with Packer (infra/packer). Never shared.
data "aws_ami" "trainer" {
  owners      = ["self"]
  most_recent = true
  filter {
    name   = "name"
    values = ["humanoid-trainer-*"]
  }
  filter {
    name   = "state"
    values = ["available"]
  }
}

resource "aws_launch_template" "trainer" {
  name                                 = "humanoid-trainer"
  description                          = "GPU spot de entrenamiento: sin entrada, SSM, apagado forzado"
  image_id                             = data.aws_ami.trainer.id
  instance_initiated_shutdown_behavior = "terminate"
  update_default_version               = true
  ebs_optimized                        = true

  iam_instance_profile {
    name = aws_iam_instance_profile.trainer.name
  }

  network_interfaces {
    associate_public_ip_address = true # reaches the internet via the IGW (no NAT); accepts no inbound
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

  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = 150
      volume_type           = "gp3"
      delete_on_termination = true
      encrypted             = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2
    http_put_response_hop_limit = 2
  }

  monitoring {
    enabled = false # detailed monitoring costs money
  }

  user_data = base64encode(<<-EOT
    #!/bin/bash
    # Cost safeguard: forced shutdown; with shutdown_behavior=terminate the instance is deleted.
    shutdown -h +${var.max_runtime_minutes} "humanoid: tiempo máximo alcanzado"
  EOT
  )

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "humanoid-trainer", Project = "humanoid" }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "humanoid-trainer", Project = "humanoid" }
  }

  tag_specifications {
    resource_type = "spot-instances-request"
    tags          = { Name = "humanoid-trainer", Project = "humanoid" }
  }
}

output "trainer_launch_template_id" {
  value = aws_launch_template.trainer.id
}

output "trainer_ami_id" {
  value = data.aws_ami.trainer.id
}
