# Unreal workstation AMI: Deep Learning Base (NVIDIA driver) + XFCE desktop + Amazon DCV + boot scripts.
# Unreal Engine itself is NOT in the image: it lives on the persistent data volume (/ue), installed once by
# Brandon (Epic's license is his to accept).
#
# Built on a cheap CPU spot instance (~$0.13/h, ~20 min): no GPU is needed to install.
# Usage:  make ue-ami   (from the repo root). Cost: build ~$0.10; snapshot ~$4/month (the base image needs >= 75 GB) (keep only the latest).

packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = ">= 1.3.0"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "subnet_id" {
  description = "Public subnet of the base stack (us-east-1a)."
  type        = string
  default     = "subnet-0481604e496f70b73"
}

variable "security_group_id" {
  description = "humanoid-trainer SG: no inbound, outbound only."
  type        = string
  default     = "sg-0f70aac02b253aa4c"
}

locals {
  stamp = formatdate("YYYYMMDD-hhmm", timestamp())
}

source "amazon-ebs" "ue" {
  region          = var.region
  profile         = "humanoid"
  ami_name        = "humanoid-ue-${local.stamp}"
  ami_description = "Unreal workstation: NVIDIA driver + XFCE + Amazon DCV (Unreal on the data volume)"

  source_ami_filter {
    filters = {
      name                = "Deep Learning Base OSS Nvidia Driver GPU AMI (Ubuntu 24.04) *"
      architecture        = "x86_64"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }
    owners      = ["amazon"]
    most_recent = true
  }

  spot_instance_types = ["m7i.xlarge", "m6i.xlarge", "m7i-flex.xlarge", "c7i.xlarge"]
  spot_price          = "auto"

  subnet_id                   = var.subnet_id
  security_group_id           = var.security_group_id
  associate_public_ip_address = true
  iam_instance_profile        = "humanoid-trainer" # SSM only during the build

  communicator  = "ssh"
  ssh_username  = "ubuntu"
  ssh_interface = "session_manager"
  ssh_timeout   = "20m"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  aws_polling {
    delay_seconds = 30
    max_attempts  = 120
  }

  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = 80
    volume_type           = "gp3"
    delete_on_termination = true
  }

  run_tags = {
    Project = "humanoid"
    Name    = "humanoid-packer-build"
  }
  tags = {
    Project   = "humanoid"
    ManagedBy = "packer"
    Role      = "ue-workstation"
  }
  snapshot_tags = {
    Project = "humanoid"
  }
}

build {
  sources = ["source.amazon-ebs.ue"]

  # The destination directory must exist, or every file overwrites the same path.
  provisioner "shell" {
    inline = ["mkdir -p /tmp/ue-files"]
  }

  provisioner "file" {
    source      = "${path.root}/files/"
    destination = "/tmp/ue-files/"
  }

  provisioner "shell" {
    script          = "${path.root}/scripts/provision-ue.sh"
    execute_command = "chmod +x {{ .Path }}; sudo bash '{{ .Path }}'"
    timeout         = "1h"
  }

  post-processor "manifest" {
    output     = "${path.root}/manifest.json"
    strip_path = true
  }
}
